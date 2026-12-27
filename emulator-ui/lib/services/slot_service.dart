import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

/// Metadata for a single ROM slot mapped to an isolated AVD under `..\artifacts\avd\`.
class RomSlot {
  const RomSlot({
    required this.id,
    required this.name,
    required this.avdName,
    required this.apiLevel,
    required this.androidVersion,
    required this.targetRom,
    required this.description,
    required this.isBaseline,
  });

  final String id;
  final String name;
  final String avdName;
  final int apiLevel;
  final String androidVersion;
  final String targetRom;
  final String description;
  final bool isBaseline;

  String get androidApiBadge {
    if (apiLevel == 15) {
      return 'ICS $androidVersion • API $apiLevel';
    }
    if (apiLevel == 19) {
      return 'KitKat $androidVersion • API $apiLevel';
    }
    return 'Android $androidVersion • API $apiLevel';
  }

  String get shortBadge {
    if (apiLevel == 15 && isBaseline) {
      return 'ICS $androidVersion';
    }
    if (apiLevel == 19 && isBaseline) {
      return 'KitKat $androidVersion';
    }
    return name.length <= 16 ? name : '${name.substring(0, 15)}…';
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'name': name,
      'avdName': avdName,
      'apiLevel': apiLevel,
      'androidVersion': androidVersion,
      'targetRom': targetRom,
      'description': description,
      'isBaseline': isBaseline,
    };
  }

  static RomSlot? fromJson(dynamic raw) {
    if (raw is! Map) return null;
    final id = raw['id']?.toString().trim() ?? '';
    final name = raw['name']?.toString().trim() ?? '';
    final avdName = raw['avdName']?.toString().trim() ?? id;
    final apiLevel = (raw['apiLevel'] as num?)?.toInt();
    final androidVersion = raw['androidVersion']?.toString().trim() ?? '';
    final targetRom = raw['targetRom']?.toString().trim() ?? '';
    final description = raw['description']?.toString().trim() ?? '';
    final isBaseline = raw['isBaseline'] == true;

    if (id.isEmpty ||
        name.isEmpty ||
        avdName.isEmpty ||
        apiLevel == null ||
        androidVersion.isEmpty) {
      return null;
    }

    return RomSlot(
      id: id,
      name: name,
      avdName: avdName,
      apiLevel: apiLevel,
      androidVersion: androidVersion,
      targetRom: targetRom,
      description: description,
      isBaseline: isBaseline,
    );
  }
}

/// Validation and sanitization helpers for ROM slot / AVD identifiers.
class SlotIdValidator {
  const SlotIdValidator._();

  static final RegExp validIdPattern = RegExp(r'^[A-Za-z0-9][A-Za-z0-9_-]{0,47}$');

  static String? validateId(String raw) {
    final id = raw.trim();
    if (id.isEmpty) {
      return 'Slot ID cannot be empty.';
    }
    if (id.length > 48) {
      return 'Slot ID must be 48 characters or fewer.';
    }
    if (id.contains('..')) {
      return 'Invalid slot ID.';
    }
    if (!validIdPattern.hasMatch(id)) {
      return 'Start with a letter/digit; use only letters, digits, "_" or "-".';
    }
    return null;
  }

  static String sanitizeId(String raw) {
    var out = raw.trim().toLowerCase();
    out = out.replaceAll(RegExp(r'[^a-z0-9_-]+'), '_');
    out = out.replaceAll(RegExp(r'_+'), '_');
    out = out.replaceAll(RegExp(r'-+'), '-');
    out = out.replaceAll(RegExp(r'^[_-]+|[_-]+$'), '');
    if (out.length > 48) {
      out = out.substring(0, 48);
      out = out.replaceAll(RegExp(r'[_-]+$'), '');
    }
    return out;
  }
}

/// Outcome of a slot switch, clone, or delete operation.
class SlotOpResult {
  const SlotOpResult({
    required this.ok,
    required this.message,
    this.slot,
  });

  final bool ok;
  final String message;
  final RomSlot? slot;
}

/// Manages multi-ROM slots backed by `..\artifacts\avd\slots.json`.
class SlotService extends ChangeNotifier {
  SlotService({
    required this.avdDir,
    required this.slotsRegistryPath,
    required this.isEmulatorStopped,
    this.onActiveSlotChanged,
  });

  final String avdDir;
  final String slotsRegistryPath;
  final bool Function() isEmulatorStopped;
  final void Function(RomSlot slot)? onActiveSlotChanged;

  static const String defaultActiveSlotId = 'tassve_ics_base';

  static const List<RomSlot> defaultBaselineSlots = <RomSlot>[
    RomSlot(
      id: 'tassve_ics_base',
      name: 'ICS 4.0.3 (Baseline)',
      avdName: 'tassve_ics_base',
      apiLevel: 15,
      androidVersion: '4.0.3',
      targetRom: 'CM9 Beta 5.1 MTD',
      description:
          'Unmodified Android 4.0.3 (API 15) goldfish baseline constrained to GT-S5570I hardware.',
      isBaseline: true,
    ),
    RomSlot(
      id: 'tassve_kk_base',
      name: 'KitKat 4.4.2 (Baseline)',
      avdName: 'tassve_kk_base',
      apiLevel: 19,
      androidVersion: '4.4.2',
      targetRom: 'CM11 Final MTD',
      description:
          'Unmodified Android 4.4.2 (API 19) goldfish baseline constrained to GT-S5570I hardware.',
      isBaseline: true,
    ),
  ];

  List<RomSlot> _slots = List<RomSlot>.from(defaultBaselineSlots);
  String _activeSlotId = defaultActiveSlotId;
  final Map<String, int> _slotDiskBytes = <String, int>{};
  bool _isBusy = false;
  String? _operationSummary;
  bool _disposed = false;

  List<RomSlot> get slots => List<RomSlot>.unmodifiable(_slots);
  String get activeSlotId => _activeSlotId;
  RomSlot get activeSlot {
    for (final s in _slots) {
      if (s.id == _activeSlotId) return s;
    }
    return _slots.first;
  }

  Map<String, int> get slotDiskBytes =>
      Map<String, int>.unmodifiable(_slotDiskBytes);
  bool get isBusy => _isBusy;
  String? get operationSummary => _operationSummary;

  static String formatSizeMb(int? bytes) {
    if (bytes == null || bytes < 0) return '—';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  void _notify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  /// Synchronously loads `slots.json` or auto-seeds the two baseline slots.
  void loadSync() {
    final file = File(slotsRegistryPath);
    if (!file.existsSync()) {
      _resetToDefaultsAndWriteSync();
      return;
    }

    try {
      final raw = file.readAsStringSync(encoding: utf8);
      final parsed = _parseRegistry(raw);
      if (parsed == null) {
        _resetToDefaultsAndWriteSync();
        return;
      }
      _slots = parsed.slots;
      _activeSlotId = parsed.activeSlotId;
    } catch (_) {
      _resetToDefaultsAndWriteSync();
    }
  }

  Future<void> reload() async {
    loadSync();
    _notify();
    await refreshDiskUsage();
  }

  void _resetToDefaultsAndWriteSync() {
    _slots = List<RomSlot>.from(defaultBaselineSlots);
    _activeSlotId = defaultActiveSlotId;
    try {
      _writeRegistryAtomicSync();
    } catch (_) {
      // Directory may not exist in unit tests that skip disk creation.
    }
  }

  ({String activeSlotId, List<RomSlot> slots})? _parseRegistry(String raw) {
    final decoded = jsonDecode(raw);
    if (decoded is! Map) return null;
    final rawSlots = decoded['slots'];
    if (rawSlots is! List || rawSlots.isEmpty) return null;

    final parsedSlots = <RomSlot>[];
    final seenIds = <String>{};
    for (final item in rawSlots) {
      final slot = RomSlot.fromJson(item);
      if (slot == null || seenIds.contains(slot.id)) continue;
      seenIds.add(slot.id);
      parsedSlots.add(slot);
    }
    if (parsedSlots.isEmpty) return null;

    final activeRaw = decoded['activeSlotId']?.toString().trim() ?? '';
    final activeId = seenIds.contains(activeRaw)
        ? activeRaw
        : parsedSlots.first.id;
    return (activeSlotId: activeId, slots: parsedSlots);
  }

  void _writeRegistryAtomicSync() {
    final target = File(slotsRegistryPath);
    target.parent.createSync(recursive: true);
    final payload = const JsonEncoder.withIndent('  ').convert(<String, dynamic>{
      'activeSlotId': _activeSlotId,
      'slots': _slots.map((s) => s.toJson()).toList(growable: false),
    });

    final tmp = File('${target.path}.tmp');
    tmp.writeAsStringSync('$payload\n', encoding: utf8, flush: true);
    try {
      tmp.renameSync(target.path);
    } catch (_) {
      // Windows fallback when destination already exists on some filesystems.
      tmp.copySync(target.path);
      if (tmp.existsSync()) {
        tmp.deleteSync();
      }
    }
  }

  Future<void> _writeRegistryAtomic() async {
    final target = File(slotsRegistryPath);
    await target.parent.create(recursive: true);
    final payload = const JsonEncoder.withIndent('  ').convert(<String, dynamic>{
      'activeSlotId': _activeSlotId,
      'slots': _slots.map((s) => s.toJson()).toList(growable: false),
    });

    final tmp = File('${target.path}.tmp');
    await tmp.writeAsString('$payload\n', encoding: utf8, flush: true);
    try {
      await tmp.rename(target.path);
    } catch (_) {
      await tmp.copy(target.path);
      if (await tmp.exists()) {
        await tmp.delete();
      }
    }
  }

  /// Calculates total AVD disk size (`.ini` + `.avd\`) for each registered slot.
  Future<void> refreshDiskUsage() async {
    final sep = Platform.pathSeparator;
    final sizes = <String, int>{};

    for (final slot in _slots) {
      var total = 0;
      final iniFile = File('$avdDir$sep${slot.avdName}.ini');
      if (await iniFile.exists()) {
        total += await iniFile.length();
      }
      final dir = Directory('$avdDir$sep${slot.avdName}.avd');
      if (await dir.exists()) {
        await for (final entity in dir.list(recursive: true, followLinks: false)) {
          if (entity is File) {
            try {
              total += await entity.length();
            } catch (_) {
              // Ignore transient files disappearing during scan.
            }
          }
        }
      }
      sizes[slot.id] = total;
    }

    _slotDiskBytes
      ..clear()
      ..addAll(sizes);
    _notify();
  }

  /// Switches the active ROM slot (strictly blocked while emulator is not Stopped).
  Future<SlotOpResult> switchSlot(String id) async {
    if (!isEmulatorStopped()) {
      return const SlotOpResult(
        ok: false,
        message: 'Stop emulator before switching ROM slots.',
      );
    }

    RomSlot? target;
    for (final s in _slots) {
      if (s.id == id) {
        target = s;
        break;
      }
    }
    if (target == null) {
      return SlotOpResult(ok: false, message: 'Slot "$id" not found.');
    }
    if (target.id == _activeSlotId) {
      return SlotOpResult(
        ok: true,
        message: '"${target.name}" is already active.',
        slot: target,
      );
    }

    _activeSlotId = target.id;
    await _writeRegistryAtomic();
    _operationSummary = 'Switched active slot to "${target.name}".';
    _notify();
    onActiveSlotChanged?.call(target);
    return SlotOpResult(
      ok: true,
      message: _operationSummary!,
      slot: target,
    );
  }

  /// Clones an existing slot's `.ini` and `.avd\` directory to a new AVD slot.
  Future<SlotOpResult> cloneSlot({
    required String sourceId,
    required String newId,
    required String newName,
  }) async {
    if (!isEmulatorStopped()) {
      return const SlotOpResult(
        ok: false,
        message: 'Stop emulator before cloning ROM slots.',
      );
    }

    final cleanId = newId.trim();
    final cleanName = newName.trim();
    final idError = SlotIdValidator.validateId(cleanId);
    if (idError != null) {
      return SlotOpResult(ok: false, message: idError);
    }
    if (cleanName.isEmpty) {
      return const SlotOpResult(
        ok: false,
        message: 'Slot display name cannot be empty.',
      );
    }

    RomSlot? source;
    for (final s in _slots) {
      if (s.id == sourceId) {
        source = s;
      }
      if (s.id == cleanId || s.avdName == cleanId) {
        return SlotOpResult(
          ok: false,
          message: 'A slot with ID "$cleanId" already exists.',
        );
      }
    }
    if (source == null) {
      return SlotOpResult(ok: false, message: 'Source slot "$sourceId" not found.');
    }

    final sep = Platform.pathSeparator;
    final srcIni = File('$avdDir$sep${source.avdName}.ini');
    final srcAvdDir = Directory('$avdDir$sep${source.avdName}.avd');
    final dstIni = File('$avdDir$sep$cleanId.ini');
    final dstAvdDir = Directory('$avdDir$sep$cleanId.avd');

    if (!await srcIni.exists() || !await srcAvdDir.exists()) {
      return SlotOpResult(
        ok: false,
        message: 'Source AVD files missing for "${source.avdName}".',
      );
    }
    if (await dstIni.exists() || await dstAvdDir.exists()) {
      return SlotOpResult(
        ok: false,
        message: 'AVD directory or .ini already exists for "$cleanId".',
      );
    }

    _isBusy = true;
    _operationSummary = 'Cloning "${source.name}" to "$cleanName"...';
    _notify();

    try {
      await _copyDirectoryFiltered(srcAvdDir, dstAvdDir);

      // Update `<newId>.ini` paths (UTF-8 without BOM).
      final srcIniText = await srcIni.readAsString(encoding: utf8);
      final updatedAvdIni = _rewriteIniKeys(
        srcIniText,
        <String, String>{
          'path': dstAvdDir.absolute.path,
          'path.rel': 'avd$sep$cleanId.avd',
        },
      );
      await dstIni.writeAsString(updatedAvdIni, encoding: utf8, flush: true);

      // Update `<newId>.avd\config.ini` identifiers and sdcard path.
      final dstConfig = File('${dstAvdDir.path}${sep}config.ini');
      if (await dstConfig.exists()) {
        final cfgText = await dstConfig.readAsString(encoding: utf8);
        final updatedCfg = _rewriteIniKeys(
          cfgText,
          <String, String>{
            'AvdId': cleanId,
            'avd.ini.displayname': cleanId,
            'sdcard.path': '${dstAvdDir.absolute.path}${sep}sdcard.img',
          },
        );
        await dstConfig.writeAsString(updatedCfg, encoding: utf8, flush: true);
      }

      final cloned = RomSlot(
        id: cleanId,
        name: cleanName,
        avdName: cleanId,
        apiLevel: source.apiLevel,
        androidVersion: source.androidVersion,
        targetRom: source.targetRom,
        description: 'Cloned from ${source.name}',
        isBaseline: false,
      );

      _slots = <RomSlot>[..._slots, cloned];
      await _writeRegistryAtomic();
      _operationSummary = 'Cloned "${source.name}" to "$cleanName".';
      await refreshDiskUsage();
      return SlotOpResult(
        ok: true,
        message: _operationSummary!,
        slot: cloned,
      );
    } catch (error) {
      // Clean up partial clone on error.
      if (await dstIni.exists()) {
        try {
          await dstIni.delete();
        } catch (_) {}
      }
      if (await dstAvdDir.exists()) {
        try {
          await dstAvdDir.delete(recursive: true);
        } catch (_) {}
      }
      _operationSummary = 'Clone failed: $error';
      return SlotOpResult(ok: false, message: _operationSummary!);
    } finally {
      _isBusy = false;
      _notify();
    }
  }

  /// Deletes a non-baseline, non-active slot and its AVD files.
  Future<SlotOpResult> deleteSlot(String id) async {
    if (!isEmulatorStopped()) {
      return const SlotOpResult(
        ok: false,
        message: 'Stop emulator before deleting ROM slots.',
      );
    }

    RomSlot? target;
    for (final s in _slots) {
      if (s.id == id) {
        target = s;
        break;
      }
    }
    if (target == null) {
      return SlotOpResult(ok: false, message: 'Slot "$id" not found.');
    }
    if (target.isBaseline) {
      return SlotOpResult(
        ok: false,
        message: 'Baseline slot "${target.name}" is protected and cannot be deleted.',
      );
    }
    if (target.id == _activeSlotId) {
      return const SlotOpResult(
        ok: false,
        message: 'Switch to another slot before deleting the active slot.',
      );
    }

    final sep = Platform.pathSeparator;
    final rootDir = Directory(avdDir).absolute;
    final iniFile = File('${rootDir.path}$sep${target.avdName}.ini').absolute;
    final targetDir =
        Directory('${rootDir.path}$sep${target.avdName}.avd').absolute;

    if (iniFile.parent.path != rootDir.path ||
        targetDir.parent.path != rootDir.path) {
      return const SlotOpResult(
        ok: false,
        message: 'Refusing to delete outside the AVD directory.',
      );
    }

    _isBusy = true;
    _operationSummary = 'Deleting slot "${target.name}"...';
    _notify();

    try {
      if (await iniFile.exists()) {
        await iniFile.delete();
      }
      if (await targetDir.exists()) {
        await targetDir.delete(recursive: true);
      }

      _slots = _slots.where((s) => s.id != target!.id).toList(growable: false);
      _slotDiskBytes.remove(target.id);
      await _writeRegistryAtomic();
      _operationSummary = 'Deleted slot "${target.name}".';
      return SlotOpResult(ok: true, message: _operationSummary!, slot: target);
    } catch (error) {
      _operationSummary = 'Delete failed: $error';
      return SlotOpResult(ok: false, message: _operationSummary!);
    } finally {
      _isBusy = false;
      _notify();
    }
  }

  static Future<void> _copyDirectoryFiltered(
    Directory source,
    Directory destination,
  ) async {
    await destination.create(recursive: true);
    final sep = Platform.pathSeparator;
    await for (final entity in source.list(followLinks: false)) {
      final name = entity.path.split(sep).last;
      if (name.endsWith('.lock') || name == 'hardware-qemu.ini') {
        continue;
      }
      final targetPath = '${destination.path}$sep$name';
      if (entity is Directory) {
        await _copyDirectoryFiltered(entity, Directory(targetPath));
      } else if (entity is File) {
        await entity.copy(targetPath);
      }
    }
  }

  static String _rewriteIniKeys(String content, Map<String, String> updates) {
    final normalized = content.replaceAll('\r\n', '\n');
    final lines = normalized.split('\n');
    final updatedKeys = <String>{};
    final out = <String>[];

    for (final line in lines) {
      final eqIdx = line.indexOf('=');
      if (eqIdx > 0) {
        final key = line.substring(0, eqIdx).trim();
        if (updates.containsKey(key)) {
          out.add('$key=${updates[key]}');
          updatedKeys.add(key);
          continue;
        }
      }
      out.add(line);
    }

    // Remove trailing empty line before appending any missing keys.
    while (out.isNotEmpty && out.last.isEmpty) {
      out.removeLast();
    }
    for (final entry in updates.entries) {
      if (!updatedKeys.contains(entry.key)) {
        out.add('${entry.key}=${entry.value}');
      }
    }
    return '${out.join('\n')}\n';
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
