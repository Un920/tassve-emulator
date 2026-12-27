import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'workspace_path_resolver.dart';

/// Name validation and sanitization helpers for AVD checkpoints.
class CheckpointValidator {
  const CheckpointValidator._();

  static const String protectedName = 'm1_clean';
  static const Set<String> protectedNames = <String>{'m1_clean', 'kk_clean'};
  static final RegExp validNamePattern = RegExp(r'^[A-Za-z0-9._-]+$');
  static final RegExp _sha256Pattern = RegExp(r'^[A-Fa-f0-9]{64}$');

  static bool isProtectedName(String name) => protectedNames.contains(name);

  static bool isValidSha256(String value) => _sha256Pattern.hasMatch(value);

  /// Returns `null` when [raw] is valid, else a short human-readable error.
  static String? validateName(String raw) {
    final name = raw.trim();
    if (name.isEmpty) {
      return 'Checkpoint name cannot be empty.';
    }
    if (name.length > 64) {
      return 'Checkpoint name must be 64 characters or fewer.';
    }
    if (name == '.' || name == '..' || name.contains('..')) {
      return 'Invalid checkpoint name.';
    }
    if (!validNamePattern.hasMatch(name)) {
      return 'Use only letters, digits, ".", "_", or "-".';
    }
    return null;
  }

  /// Converts arbitrary input into a safe checkpoint name suggestion.
  static String sanitizeName(String raw) {
    var out = raw.trim().replaceAll(RegExp(r'[^A-Za-z0-9._-]+'), '_');
    out = out.replaceAll(RegExp(r'_+'), '_');
    out = out.replaceAll(RegExp(r'^[._]+|[._]+$'), '');
    if (out.length > 64) {
      out = out.substring(0, 64);
    }
    return out;
  }
}

/// Discovered AVD checkpoint directory metadata under `..\artifacts\checkpoints\`.
class CheckpointInfo {
  const CheckpointInfo({
    required this.name,
    required this.directoryPath,
    required this.sizeBytes,
    required this.lastModified,
    required this.hasManifest,
    required this.manifestValid,
    required this.trackedFileCount,
    required this.isProtected,
    this.createdUtc,
  });

  final String name;
  final String directoryPath;
  final int sizeBytes;
  final DateTime lastModified;
  final String? createdUtc;
  final bool hasManifest;
  final bool manifestValid;
  final int trackedFileCount;
  final bool isProtected;

  String get sizeLabel => '${(sizeBytes / (1024 * 1024)).toStringAsFixed(2)} MB';
}

/// Outcome of a checkpoint save/restore/delete action.
class CheckpointOpResult {
  const CheckpointOpResult({
    required this.ok,
    required this.output,
    this.errorMessage,
  });

  final bool ok;
  final String output;
  final String? errorMessage;
}

/// Manages offline SHA256-verified AVD checkpoints via `scripts\checkpoint_avd.ps1`.
class CheckpointService extends ChangeNotifier {
  CheckpointService({
    required this.paths,
    this._activeAvdName = 'tassve_ics_base',
  });

  final WorkspacePaths paths;
  String _activeAvdName;

  List<CheckpointInfo> _checkpoints = const <CheckpointInfo>[];
  bool _isBusy = false;
  String? _operationSummary;
  final List<String> _operationLog = <String>[];
  bool _disposed = false;

  /// Returns the isolated checkpoints directory for a given AVD name.
  static String checkpointsDirForAvd(String checkpointsRoot, String avdName) {
    final sep = Platform.pathSeparator;
    var root = checkpointsRoot;
    while (root.length > 1 && (root.endsWith('/') || root.endsWith('\\'))) {
      root = root.substring(0, root.length - 1);
    }
    return '$root$sep$avdName';
  }

  String get activeAvdName => _activeAvdName;
  String get activeCheckpointsDir =>
      checkpointsDirForAvd(paths.checkpointsDir, _activeAvdName);

  List<CheckpointInfo> get checkpoints =>
      List<CheckpointInfo>.unmodifiable(_checkpoints);
  bool get isBusy => _isBusy;
  String? get operationSummary => _operationSummary;
  List<String> get operationLog => List<String>.unmodifiable(_operationLog);

  /// Updates the active AVD scope and immediately refreshes checkpoints.
  Future<void> setActiveAvd(String avdName) async {
    final clean = avdName.trim();
    if (clean.isEmpty) return;
    _activeAvdName = clean;
    await refresh();
  }

  void _notify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  void _appendLog(String line) {
    final trimmed = line.trim();
    if (trimmed.isEmpty) return;
    _operationLog.insert(0, trimmed);
    if (_operationLog.length > 30) {
      _operationLog.removeLast();
    }
  }

  Future<void> refresh() async {
    final root = Directory(activeCheckpointsDir);
    if (!await root.exists()) {
      _checkpoints = const <CheckpointInfo>[];
      _notify();
      return;
    }

    final found = <CheckpointInfo>[];
    await for (final entity in root.list(followLinks: false)) {
      if (entity is! Directory) continue;
      final sep = Platform.pathSeparator;
      final name = entity.path.split(sep).last;
      if (CheckpointValidator.validateName(name) != null) continue;

      var sizeBytes = 0;
      DateTime lastMod = (await entity.stat()).modified;
      final filesByName = <String, int>{};

      await for (final child in entity.list(followLinks: false)) {
        if (child is! File) continue;
        final st = await child.stat();
        sizeBytes += st.size;
        if (st.modified.isAfter(lastMod)) {
          lastMod = st.modified;
        }
        filesByName[child.path.split(sep).last] = st.size;
      }

      final manifestFile = File('${entity.path}${sep}metadata.json');
      var hasManifest = false;
      var manifestValid = false;
      var trackedFileCount = 0;
      String? createdUtc;

      if (await manifestFile.exists()) {
        hasManifest = true;
        try {
          final decoded = jsonDecode(await manifestFile.readAsString());
          if (decoded is Map<String, dynamic>) {
            createdUtc = decoded['created_utc'] as String?;
            final rawFiles = decoded['files'];
            if (rawFiles is List && rawFiles.isNotEmpty) {
              var allOk = true;
              final seen = <String>{};
              for (final item in rawFiles) {
                if (item is! Map) {
                  allOk = false;
                  break;
                }
                final fileName = item['file']?.toString() ?? '';
                final expectedBytes = (item['bytes'] as num?)?.toInt();
                final sha256 = item['sha256']?.toString() ?? '';
                if (fileName.isEmpty ||
                    expectedBytes == null ||
                    !CheckpointValidator.isValidSha256(sha256)) {
                  allOk = false;
                  break;
                }
                if (filesByName[fileName] != expectedBytes) {
                  allOk = false;
                  break;
                }
                seen.add(fileName);
              }
              trackedFileCount = seen.length;
              manifestValid = allOk &&
                  seen.contains('userdata-qemu.img') &&
                  seen.contains('cache.img');
            }
          }
        } catch (_) {
          manifestValid = false;
        }
      }

      found.add(
        CheckpointInfo(
          name: name,
          directoryPath: entity.path,
          sizeBytes: sizeBytes,
          lastModified: lastMod,
          createdUtc: createdUtc,
          hasManifest: hasManifest,
          manifestValid: manifestValid,
          trackedFileCount: trackedFileCount,
          isProtected: CheckpointValidator.isProtectedName(name),
        ),
      );
    }

    found.sort((a, b) {
      if (a.isProtected != b.isProtected) {
        return a.isProtected ? -1 : 1;
      }
      return b.lastModified.compareTo(a.lastModified);
    });

    _checkpoints = found;
    _notify();
  }

  Future<CheckpointOpResult> saveCheckpoint(
    String rawName, {
    bool force = false,
    Future<void> Function()? stopEmulatorIfNeeded,
  }) async {
    final name = rawName.trim();
    final err = CheckpointValidator.validateName(name);
    if (err != null) {
      return CheckpointOpResult(ok: false, output: '', errorMessage: err);
    }

    _isBusy = true;
    _operationSummary = 'Saving checkpoint "$name"...';
    _appendLog(_operationSummary!);
    _notify();

    try {
      if (stopEmulatorIfNeeded != null) {
        await stopEmulatorIfNeeded();
      }
      final args = <String>[
        '-NoProfile',
        '-NonInteractive',
        '-ExecutionPolicy',
        'Bypass',
        '-File',
        paths.checkpointScriptPath,
        '-Action',
        'save',
        '-AvdName',
        _activeAvdName,
        '-Name',
        name,
        if (force) '-Force',
      ];
      final res = await Process.run(
        'powershell.exe',
        args,
        workingDirectory: paths.repoRoot,
        runInShell: false,
      ).timeout(const Duration(seconds: 60));

      final out = '${res.stdout}\n${res.stderr}'.trim();
      for (final line in out.split('\n')) {
        _appendLog(line);
      }

      if (res.exitCode != 0) {
        _operationSummary = 'Save failed for "$name".';
        return CheckpointOpResult(
          ok: false,
          output: out,
          errorMessage: out.isEmpty ? 'Exit code ${res.exitCode}' : out,
        );
      }

      _operationSummary = 'Saved checkpoint "$name".';
      await refresh();
      return CheckpointOpResult(ok: true, output: out);
    } catch (error) {
      _operationSummary = 'Save error: $error';
      _appendLog(_operationSummary!);
      return CheckpointOpResult(
        ok: false,
        output: '',
        errorMessage: error.toString(),
      );
    } finally {
      _isBusy = false;
      _notify();
    }
  }

  Future<CheckpointOpResult> restoreCheckpoint(
    String rawName, {
    Future<void> Function()? stopEmulatorIfNeeded,
  }) async {
    final name = rawName.trim();
    final err = CheckpointValidator.validateName(name);
    if (err != null) {
      return CheckpointOpResult(ok: false, output: '', errorMessage: err);
    }

    _isBusy = true;
    _operationSummary = 'Restoring checkpoint "$name"...';
    _appendLog(_operationSummary!);
    _notify();

    try {
      if (stopEmulatorIfNeeded != null) {
        await stopEmulatorIfNeeded();
      }
      final res = await Process.run(
        'powershell.exe',
        <String>[
          '-NoProfile',
          '-NonInteractive',
          '-ExecutionPolicy',
          'Bypass',
          '-File',
          paths.checkpointScriptPath,
          '-Action',
          'restore',
          '-AvdName',
          _activeAvdName,
          '-Name',
          name,
        ],
        workingDirectory: paths.repoRoot,
        runInShell: false,
      ).timeout(const Duration(seconds: 60));

      final out = '${res.stdout}\n${res.stderr}'.trim();
      for (final line in out.split('\n')) {
        _appendLog(line);
      }

      if (res.exitCode != 0) {
        _operationSummary = 'Restore failed for "$name".';
        return CheckpointOpResult(
          ok: false,
          output: out,
          errorMessage: out.isEmpty ? 'Exit code ${res.exitCode}' : out,
        );
      }

      _operationSummary = 'Restored checkpoint "$name" (SHA256 verified).';
      await refresh();
      return CheckpointOpResult(ok: true, output: out);
    } catch (error) {
      _operationSummary = 'Restore error: $error';
      _appendLog(_operationSummary!);
      return CheckpointOpResult(
        ok: false,
        output: '',
        errorMessage: error.toString(),
      );
    } finally {
      _isBusy = false;
      _notify();
    }
  }

  Future<CheckpointOpResult> deleteCheckpoint(
    String rawName, {
    bool allowProtected = false,
  }) async {
    final name = rawName.trim();
    final err = CheckpointValidator.validateName(name);
    if (err != null) {
      return CheckpointOpResult(ok: false, output: '', errorMessage: err);
    }
    if (CheckpointValidator.isProtectedName(name) && !allowProtected) {
      return CheckpointOpResult(
        ok: false,
        output: '',
        errorMessage: 'Baseline checkpoint "$name" is protected.',
      );
    }

    _isBusy = true;
    _operationSummary = 'Deleting checkpoint "$name"...';
    _notify();

    try {
      final rootDir = Directory(activeCheckpointsDir).absolute;
      final targetDir =
          Directory('${rootDir.path}${Platform.pathSeparator}$name').absolute;

      // Ensure target is strictly a direct child of activeCheckpointsDir.
      if (targetDir.parent.path != rootDir.path) {
        return const CheckpointOpResult(
          ok: false,
          output: '',
          errorMessage: 'Refusing to delete outside checkpoints directory.',
        );
      }
      if (!await targetDir.exists()) {
        return CheckpointOpResult(
          ok: false,
          output: '',
          errorMessage: 'Checkpoint "$name" does not exist.',
        );
      }

      await targetDir.delete(recursive: true);
      _operationSummary = 'Deleted checkpoint "$name".';
      _appendLog(_operationSummary!);
      await refresh();
      return CheckpointOpResult(ok: true, output: _operationSummary!);
    } catch (error) {
      _operationSummary = 'Delete error: $error';
      _appendLog(_operationSummary!);
      return CheckpointOpResult(
        ok: false,
        output: '',
        errorMessage: error.toString(),
      );
    } finally {
      _isBusy = false;
      _notify();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
