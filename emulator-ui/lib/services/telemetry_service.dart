import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

/// Lifecycle states for the persistent 1 Hz ADB telemetry stream.
enum TelemetryStatus {
  offline,
  connecting,
  live,
  error;

  String get label {
    switch (this) {
      case TelemetryStatus.offline:
        return 'Offline';
      case TelemetryStatus.connecting:
        return 'Connecting…';
      case TelemetryStatus.live:
        return 'Live • 1 Hz';
      case TelemetryStatus.error:
        return 'Error';
    }
  }
}

/// Raw cumulative CPU tick counters from Linux 2.6 `/proc/stat`.
class CpuTickSample {
  const CpuTickSample({
    required this.user,
    required this.nice,
    required this.system,
    required this.idle,
    this.iowait = 0,
    this.irq = 0,
    this.softirq = 0,
    this.steal = 0,
  });

  final int user;
  final int nice;
  final int system;
  final int idle;
  final int iowait;
  final int irq;
  final int softirq;
  final int steal;

  int get userAll => user + nice;
  int get systemAll => system + irq + softirq + steal;
  int get idleAll => idle + iowait;
  int get total => userAll + systemAll + idleAll;
}

/// Delta CPU utilization percentages clamped to `0..100`.
class CpuUsageSnapshot {
  const CpuUsageSnapshot({
    required this.totalBusyPct,
    required this.userPct,
    required this.systemPct,
    required this.idlePct,
  });

  final double totalBusyPct;
  final double userPct;
  final double systemPct;
  final double idlePct;
}

/// Android 4.0.3 / Linux 2.6 memory snapshot (no `MemAvailable`).
class MemorySnapshot {
  const MemorySnapshot({
    required this.totalMb,
    required this.freeMb,
    required this.buffersMb,
    required this.cachedMb,
    required this.activeUsedMb,
  });

  static const double hardwareCapMb = 270.0;

  final double totalMb;
  final double freeMb;
  final double buffersMb;

  /// Combined `Cached + Buffers` in MiB.
  final double cachedMb;

  /// `max(0, MemTotal - MemFree - Buffers - Cached)` in MiB.
  final double activeUsedMb;

  double get reservedGapMb => math.max(0.0, totalMb - hardwareCapMb);
}

/// Parsed Android 4.0.3 Toolbox `df` partition entry.
class StoragePartitionInfo {
  const StoragePartitionInfo({
    required this.mount,
    required this.totalMb,
    required this.usedMb,
    required this.freeMb,
    required this.usedLabel,
    required this.totalLabel,
  });

  final String mount;
  final double totalMb;
  final double usedMb;
  final double freeMb;
  final String usedLabel;
  final String totalLabel;

  double get fraction =>
      totalMb <= 0 ? 0.0 : (usedMb / totalMb).clamp(0.0, 1.0);

  int get percent => (fraction * 100.0).round();
}

/// Pure parsers for Android 4.0.3 `/proc/stat`, `/proc/meminfo`, and Toolbox `df`.
class TelemetryParser {
  const TelemetryParser._();

  static const List<String> defaultTargetMounts = <String>[
    '/system',
    '/data',
    '/cache',
    '/mnt/sdcard',
  ];

  static const List<String> _sdcardAliasMounts = <String>[
    '/mnt/sdcard',
    '/storage/sdcard',
  ];

  static final RegExp _ws = RegExp(r'\s+');
  static final RegExp _memLine = RegExp(r'^([A-Za-z0-9_()]+):\s+(\d+)\s*kB', caseSensitive: false);
  static final RegExp _sizeToken = RegExp(r'^(\d+(?:\.\d+)?)([BKMGT]?)$', caseSensitive: false);

  /// Parses the aggregate `cpu ` line from `/proc/stat` (ignores `cpu0`, etc.).
  static CpuTickSample? parseProcStatLine(String line) {
    final trimmed = line.trim();
    if (!trimmed.startsWith('cpu')) return null;
    final parts = trimmed.split(_ws);
    if (parts.isEmpty || parts[0] != 'cpu') return null;
    if (parts.length < 5) return null;

    int valAt(int idx) => idx < parts.length ? (int.tryParse(parts[idx]) ?? 0) : 0;

    return CpuTickSample(
      user: valAt(1),
      nice: valAt(2),
      system: valAt(3),
      idle: valAt(4),
      iowait: valAt(5),
      irq: valAt(6),
      softirq: valAt(7),
      steal: valAt(8),
    );
  }

  /// Computes exact delta CPU usage between two `/proc/stat` samples.
  static CpuUsageSnapshot computeCpuDelta(CpuTickSample prev, CpuTickSample curr) {
    final dUser = math.max(0, curr.userAll - prev.userAll);
    final dSys = math.max(0, curr.systemAll - prev.systemAll);
    final dIdle = math.max(0, curr.idleAll - prev.idleAll);
    final dTotal = curr.total - prev.total;

    if (dTotal <= 0) {
      return const CpuUsageSnapshot(
        totalBusyPct: 0.0,
        userPct: 0.0,
        systemPct: 0.0,
        idlePct: 100.0,
      );
    }

    final userPct = (dUser * 100.0 / dTotal).clamp(0.0, 100.0);
    final systemPct = (dSys * 100.0 / dTotal).clamp(0.0, 100.0);
    final idlePct = (dIdle * 100.0 / dTotal).clamp(0.0, 100.0);
    final busyPct = ((dTotal - dIdle) * 100.0 / dTotal).clamp(0.0, 100.0);

    return CpuUsageSnapshot(
      totalBusyPct: busyPct,
      userPct: userPct,
      systemPct: systemPct,
      idlePct: idlePct,
    );
  }

  /// Parses Android 4.0.3 `/proc/meminfo` without relying on `MemAvailable`.
  static MemorySnapshot? parseProcMeminfo(String text) {
    int? totalKb;
    var freeKb = 0;
    var buffersKb = 0;
    var cachedKb = 0;

    for (final raw in text.split('\n')) {
      final line = raw.trim();
      final match = _memLine.firstMatch(line);
      if (match == null) continue;
      final key = match.group(1);
      final value = int.tryParse(match.group(2) ?? '');
      if (value == null) continue;

      switch (key) {
        case 'MemTotal':
          totalKb = value;
          break;
        case 'MemFree':
          freeKb = value;
          break;
        case 'Buffers':
          buffersKb = value;
          break;
        case 'Cached':
          cachedKb = value;
          break;
      }
    }

    if (totalKb == null || totalKb <= 0) return null;

    final activeKb = math.max(0, totalKb - freeKb - buffersKb - cachedKb);
    return MemorySnapshot(
      totalMb: totalKb / 1024.0,
      freeMb: freeKb / 1024.0,
      buffersMb: buffersKb / 1024.0,
      cachedMb: (cachedKb + buffersKb) / 1024.0,
      activeUsedMb: activeKb / 1024.0,
    );
  }

  /// Parses Toolbox `df` size tokens (`B`, `K`, `M`, `G`, `T`) into MiB.
  static double? parseSizeToMb(String token) {
    final trimmed = token.trim();
    final match = _sizeToken.firstMatch(trimmed);
    if (match == null) return null;
    final numVal = double.tryParse(match.group(1) ?? '');
    if (numVal == null) return null;
    final unit = (match.group(2) ?? '').toUpperCase();
    switch (unit) {
      case 'B':
      case '':
        return numVal / (1024.0 * 1024.0);
      case 'K':
        return numVal / 1024.0;
      case 'M':
        return numVal;
      case 'G':
        return numVal * 1024.0;
      case 'T':
        return numVal * 1024.0 * 1024.0;
      default:
        return null;
    }
  }

  /// Parses Android 4.0.3 / 4.4 Toolbox `df` output (`Filesystem Size Used Free Blksize`).
  static List<StoragePartitionInfo> parseAndroidDf(
    String text, {
    List<String> targetMounts = defaultTargetMounts,
  }) {
    final byMount = <String, StoragePartitionInfo>{};
    final targets = <String>{
      ...targetMounts,
      if (targetMounts.contains('/mnt/sdcard')) ..._sdcardAliasMounts,
    };

    for (final raw in text.split('\n')) {
      final line = raw.trim();
      if (line.isEmpty || line.startsWith('Filesystem')) continue;
      final parts = line.split(_ws);
      if (parts.length < 4) continue;
      final mount = parts[0];
      if (!targets.contains(mount)) continue;

      final totalMb = parseSizeToMb(parts[1]);
      final usedMb = parseSizeToMb(parts[2]);
      final freeMb = parseSizeToMb(parts[3]);
      if (totalMb == null || usedMb == null || freeMb == null) continue;

      byMount[mount] = StoragePartitionInfo(
        mount: mount,
        totalMb: totalMb,
        usedMb: usedMb,
        freeMb: freeMb,
        usedLabel: parts[2],
        totalLabel: parts[1],
      );
    }

    final result = <StoragePartitionInfo>[];
    for (final mount in targetMounts) {
      final info = byMount[mount] ??
          (mount == '/mnt/sdcard' ? byMount['/storage/sdcard'] : null);
      if (info != null) {
        result.add(info);
      }
    }
    return result;
  }
}

/// Single persistent 1 Hz `adb -s <serial> shell` telemetry streamer.
///
/// Never spawns a new `adb` process per tick; uses POSIX `mksh` builtins to
/// read `/proc/stat` and `/proc/meminfo` every 1s and `df` every 5s.
class TelemetryService extends ChangeNotifier {
  TelemetryService({
    required this.adbExecutablePath,
    this.historyCapacity = 60,
  });

  final String adbExecutablePath;
  final int historyCapacity;

  static const String _loopScript =
      'i=0; '
      'while true; do '
      'echo __FRAME_BEGIN__; '
      'echo __STAT__; '
      'read -r line < /proc/stat && echo "\$line"; '
      'echo __MEM__; '
      'cat /proc/meminfo; '
      'case \$i in '
      '0) echo __DF__; df; i=1;; '
      '1) i=2;; '
      '2) i=3;; '
      '3) i=4;; '
      '*) i=0;; '
      'esac; '
      'echo __FRAME_END__; '
      'sleep 1; '
      'done';

  TelemetryStatus _status = TelemetryStatus.offline;
  CpuUsageSnapshot? _latestCpu;
  CpuTickSample? _prevTick;
  MemorySnapshot? _latestMemory;
  List<StoragePartitionInfo> _storagePartitions = const <StoragePartitionInfo>[];
  final ListQueue<double> _cpuHistory = ListQueue<double>();
  int _framesReceived = 0;
  String? _lastError;

  Process? _process;
  StreamSubscription<String>? _stdoutSub;
  StreamSubscription<String>? _stderrSub;
  bool _running = false;
  bool _disposed = false;
  int _generation = 0;

  // Frame assembly state.
  String _section = '';
  String _statLine = '';
  final StringBuffer _memBuf = StringBuffer();
  final StringBuffer _dfBuf = StringBuffer();

  TelemetryStatus get status => _status;
  CpuUsageSnapshot? get latestCpu => _latestCpu;
  MemorySnapshot? get latestMemory => _latestMemory;
  List<StoragePartitionInfo> get storagePartitions =>
      List<StoragePartitionInfo>.unmodifiable(_storagePartitions);
  List<double> get cpuHistory => List<double>.unmodifiable(_cpuHistory);
  int get framesReceived => _framesReceived;
  String? get lastError => _lastError;

  void _notify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  Future<void> start(String serial) async {
    if (_disposed) return;
    final gen = ++_generation;
    await _killProcess();
    _running = true;
    _prevTick = null;
    _framesReceived = 0;
    _lastError = null;
    _section = '';
    _statLine = '';
    _memBuf.clear();
    _dfBuf.clear();
    _status = TelemetryStatus.connecting;
    _notify();

    unawaited(_runLoop(serial, gen));
  }

  Future<void> stop() async {
    _generation++;
    _running = false;
    await _killProcess();
    _prevTick = null;
    _latestCpu = null;
    _latestMemory = null;
    _storagePartitions = const <StoragePartitionInfo>[];
    _cpuHistory.clear();
    _framesReceived = 0;
    _lastError = null;
    _status = TelemetryStatus.offline;
    _notify();
  }

  Future<void> _runLoop(String serial, int gen) async {
    while (_running && !_disposed && gen == _generation) {
      try {
        final proc = await Process.start(
          adbExecutablePath,
          <String>['-s', serial, 'shell', _loopScript],
          runInShell: false,
        );
        if (!_running || _disposed || gen != _generation) {
          proc.kill(ProcessSignal.sigkill);
          return;
        }
        _process = proc;

        _stdoutSub = proc.stdout
            .transform(const Utf8Decoder(allowMalformed: true))
            .transform(const LineSplitter())
            .listen(_handleLine);
        _stderrSub = proc.stderr
            .transform(const Utf8Decoder(allowMalformed: true))
            .transform(const LineSplitter())
            .listen((line) {
          final t = line.trim();
          if (t.isNotEmpty && _running && gen == _generation) {
            _lastError = t;
          }
        });

        await proc.exitCode;
        await _stdoutSub?.cancel();
        await _stderrSub?.cancel();
        _stdoutSub = null;
        _stderrSub = null;
        if (identical(_process, proc)) {
          _process = null;
        }
      } catch (error) {
        if (!_running || _disposed || gen != _generation) {
          return;
        }
        _lastError = error.toString();
        _status = TelemetryStatus.error;
        _notify();
      }

      if (!_running || _disposed || gen != _generation) {
        return;
      }
      _prevTick = null;
      _status = TelemetryStatus.connecting;
      _notify();
      await Future<void>.delayed(const Duration(milliseconds: 1500));
    }
  }

  void _handleLine(String rawLine) {
    if (!_running || _disposed) return;
    final line = rawLine.replaceAll('\r', '').trim();
    if (line.isEmpty) return;

    switch (line) {
      case '__FRAME_BEGIN__':
        _section = '';
        _statLine = '';
        _memBuf.clear();
        _dfBuf.clear();
        return;
      case '__STAT__':
        _section = 'stat';
        return;
      case '__MEM__':
        _section = 'mem';
        return;
      case '__DF__':
        _section = 'df';
        return;
      case '__FRAME_END__':
        _commitFrame();
        _section = '';
        return;
    }

    switch (_section) {
      case 'stat':
        if (_statLine.isEmpty) {
          _statLine = line;
        }
        break;
      case 'mem':
        _memBuf.writeln(line);
        break;
      case 'df':
        _dfBuf.writeln(line);
        break;
    }
  }

  void _commitFrame() {
    var updated = false;

    if (_statLine.isNotEmpty) {
      final tick = TelemetryParser.parseProcStatLine(_statLine);
      if (tick != null) {
        final prev = _prevTick;
        _prevTick = tick;
        if (prev != null) {
          final cpu = TelemetryParser.computeCpuDelta(prev, tick);
          _latestCpu = cpu;
          _cpuHistory.addLast(cpu.totalBusyPct);
          while (_cpuHistory.length > historyCapacity) {
            _cpuHistory.removeFirst();
          }
          updated = true;
        }
      }
    }

    if (_memBuf.isNotEmpty) {
      final mem = TelemetryParser.parseProcMeminfo(_memBuf.toString());
      if (mem != null) {
        _latestMemory = mem;
        updated = true;
      }
    }

    if (_dfBuf.isNotEmpty) {
      final partitions = TelemetryParser.parseAndroidDf(_dfBuf.toString());
      if (partitions.isNotEmpty) {
        _storagePartitions = partitions;
        updated = true;
      }
    }

    if (updated) {
      _framesReceived++;
      _status = TelemetryStatus.live;
      _lastError = null;
      _notify();
    }
  }

  Future<void> _killProcess() async {
    final subOut = _stdoutSub;
    final subErr = _stderrSub;
    _stdoutSub = null;
    _stderrSub = null;
    final proc = _process;
    _process = null;
    proc?.kill(ProcessSignal.sigkill);
    await subOut?.cancel();
    await subErr?.cancel();
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    _running = false;
    final proc = _process;
    _process = null;
    proc?.kill(ProcessSignal.sigkill);
    unawaited(_stdoutSub?.cancel());
    unawaited(_stderrSub?.cancel());
    super.dispose();
  }
}
