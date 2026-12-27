import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

/// Standard Android logcat severity levels ordered by priority.
enum LogcatLevel {
  verbose('V', 0),
  debug('D', 1),
  info('I', 2),
  warn('W', 3),
  error('E', 4),
  fatal('F', 5);

  const LogcatLevel(this.code, this.priority);

  final String code;
  final int priority;

  static LogcatLevel fromCode(String code) {
    switch (code.toUpperCase()) {
      case 'V':
        return LogcatLevel.verbose;
      case 'D':
        return LogcatLevel.debug;
      case 'I':
        return LogcatLevel.info;
      case 'W':
        return LogcatLevel.warn;
      case 'E':
        return LogcatLevel.error;
      case 'F':
      case 'A':
        return LogcatLevel.fatal;
      default:
        return LogcatLevel.info;
    }
  }
}

/// Structured representation of a single `logcat -v threadtime` line.
class LogcatEntry {
  const LogcatEntry({
    required this.id,
    required this.timestamp,
    required this.pid,
    required this.tid,
    required this.level,
    required this.tag,
    required this.message,
    required this.rawLine,
  });

  final int id;
  final String timestamp;
  final String pid;
  final String tid;
  final LogcatLevel level;
  final String tag;
  final String message;
  final String rawLine;
}

/// Pure parser and filter helpers for Android 4.0.3 `logcat -v threadtime`.
class LogcatParser {
  const LogcatParser._();

  static final RegExp _threadtimePattern = RegExp(
    r'^(\d{2}-\d{2}\s+\d{2}:\d{2}:\d{2}\.\d{3})\s+(\d+)\s+(\d+)\s+([VDIWEFA])\s+(.*?):\s?(.*)$',
  );

  /// Parses one `logcat -v threadtime` line with graceful fallback.
  static LogcatEntry parseLine(String rawLine, int id) {
    final cleaned = rawLine.replaceAll('\r', '').trimRight();
    final match = _threadtimePattern.firstMatch(cleaned);
    if (match != null) {
      return LogcatEntry(
        id: id,
        timestamp: match.group(1)!,
        pid: match.group(2)!,
        tid: match.group(3)!,
        level: LogcatLevel.fromCode(match.group(4)!),
        tag: match.group(5)!.trim(),
        message: match.group(6) ?? '',
        rawLine: cleaned,
      );
    }

    return LogcatEntry(
      id: id,
      timestamp: '',
      pid: '',
      tid: '',
      level: LogcatLevel.info,
      tag: 'logcat',
      message: cleaned.trim(),
      rawLine: cleaned,
    );
  }

  /// Filters entries by minimum level and case-insensitive substring query.
  static List<LogcatEntry> filterEntries(
    Iterable<LogcatEntry> entries, {
    required LogcatLevel minLevel,
    String query = '',
  }) {
    final needle = query.trim().toLowerCase();
    final hasQuery = needle.isNotEmpty;
    final out = <LogcatEntry>[];

    for (final entry in entries) {
      if (entry.level.priority < minLevel.priority) continue;
      if (hasQuery) {
        final match = entry.tag.toLowerCase().contains(needle) ||
            entry.message.toLowerCase().contains(needle) ||
            entry.pid.contains(needle) ||
            entry.rawLine.toLowerCase().contains(needle);
        if (!match) continue;
      }
      out.add(entry);
    }
    return out;
  }

  /// Builds `logcat_YYYYMMDD_HHMMSS.txt` for export.
  static String buildExportFilename(DateTime timestamp) {
    final y = timestamp.year.toString().padLeft(4, '0');
    final mo = timestamp.month.toString().padLeft(2, '0');
    final d = timestamp.day.toString().padLeft(2, '0');
    final h = timestamp.hour.toString().padLeft(2, '0');
    final mi = timestamp.minute.toString().padLeft(2, '0');
    final s = timestamp.second.toString().padLeft(2, '0');
    return 'logcat_$y$mo${d}_$h$mi$s.txt';
  }
}

/// Persistent `adb -s <serial> logcat -v threadtime` streamer with bounded buffer.
///
/// Android 4.0.3 / API 15 does NOT support `-T`, so this service uses plain
/// `logcat -v threadtime` and coalesces UI updates every 50 ms.
class LogcatService extends ChangeNotifier {
  LogcatService({
    required this.adbExecutablePath,
    this.maxEntries = 3000,
  });

  final String adbExecutablePath;
  final int maxEntries;

  final ListQueue<LogcatEntry> _entries = ListQueue<LogcatEntry>();
  Process? _process;
  StreamSubscription<String>? _stdoutSub;
  StreamSubscription<String>? _stderrSub;
  Timer? _coalesceTimer;
  String? _serial;
  bool _isStreaming = false;
  bool _isPaused = false;
  bool _dirty = false;
  bool _disposed = false;
  int _nextId = 1;
  int _generation = 0;

  List<LogcatEntry> get entries => List<LogcatEntry>.unmodifiable(_entries);
  int get entryCount => _entries.length;
  bool get isStreaming => _isStreaming;
  bool get isPaused => _isPaused;
  String? get activeSerial => _serial;

  void _notify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  /// Appends a raw line directly into the bounded buffer (also useful for tests).
  void ingestRawLine(String rawLine) {
    if (_isPaused || _disposed) return;
    final trimmed = rawLine.replaceAll('\r', '').trimRight();
    if (trimmed.isEmpty) return;

    _entries.addLast(LogcatParser.parseLine(trimmed, _nextId++));
    while (_entries.length > maxEntries) {
      _entries.removeFirst();
    }
    _dirty = true;
  }

  Future<void> start(String serial) async {
    if (_disposed) return;
    final gen = ++_generation;
    await _killProcess();
    _serial = serial;
    _isStreaming = true;
    _isPaused = false;
    _dirty = false;
    _startCoalesceTimer();
    _notify();

    try {
      final proc = await Process.start(
        adbExecutablePath,
        <String>['-s', serial, 'logcat', '-v', 'threadtime'],
        runInShell: false,
      );
      if (_disposed || gen != _generation || !_isStreaming) {
        proc.kill(ProcessSignal.sigkill);
        return;
      }
      _process = proc;

      _stdoutSub = proc.stdout
          .transform(const Utf8Decoder(allowMalformed: true))
          .transform(const LineSplitter())
          .listen(ingestRawLine);
      _stderrSub = proc.stderr
          .transform(const Utf8Decoder(allowMalformed: true))
          .transform(const LineSplitter())
          .listen((_) {});

      unawaited(
        proc.exitCode.then((_) {
          if (gen == _generation && identical(_process, proc)) {
            _process = null;
            _isStreaming = false;
            _stopCoalesceTimer();
            _notify();
          }
        }),
      );
    } catch (_) {
      if (gen == _generation) {
        _isStreaming = false;
        _stopCoalesceTimer();
        _notify();
      }
    }
  }

  Future<void> stop() async {
    _generation++;
    _isStreaming = false;
    _stopCoalesceTimer();
    await _killProcess();
    _dirty = false;
    _notify();
  }

  void pause() {
    if (_isPaused) return;
    _isPaused = true;
    _notify();
  }

  void resume() {
    if (!_isPaused) return;
    _isPaused = false;
    _notify();
  }

  void togglePause() {
    if (_isPaused) {
      resume();
    } else {
      pause();
    }
  }

  void clearView() {
    _entries.clear();
    _dirty = false;
    _notify();
  }

  Future<bool> clearDeviceBuffer() async {
    final serial = _serial;
    clearView();
    if (serial == null || serial.isEmpty) return false;
    try {
      final result = await Process.run(
        adbExecutablePath,
        <String>['-s', serial, 'logcat', '-c'],
        runInShell: false,
      ).timeout(const Duration(seconds: 5));
      return result.exitCode == 0;
    } catch (_) {
      return false;
    }
  }

  Future<File> exportLogs(
    String logsDir, {
    List<LogcatEntry>? entries,
  }) async {
    final dir = Directory(logsDir);
    await dir.create(recursive: true);

    final baseName = LogcatParser.buildExportFilename(DateTime.now());
    final sep = Platform.pathSeparator;
    var candidate = File('${dir.path}$sep$baseName');
    if (await candidate.exists()) {
      final stem = baseName.substring(0, baseName.length - 4);
      var suffix = 1;
      while (await candidate.exists()) {
        candidate = File('${dir.path}$sep${stem}_$suffix.txt');
        suffix++;
      }
    }

    final targetEntries = entries ?? _entries.toList(growable: false);
    final buffer = StringBuffer();
    for (final entry in targetEntries) {
      buffer.writeln(entry.rawLine);
    }
    await candidate.writeAsString(buffer.toString(), flush: true);
    return candidate;
  }

  void _startCoalesceTimer() {
    _stopCoalesceTimer();
    _coalesceTimer = Timer.periodic(const Duration(milliseconds: 50), (_) {
      if (_dirty && !_disposed) {
        _dirty = false;
        _notify();
      }
    });
  }

  void _stopCoalesceTimer() {
    _coalesceTimer?.cancel();
    _coalesceTimer = null;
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
    _isStreaming = false;
    _stopCoalesceTimer();
    final proc = _process;
    _process = null;
    proc?.kill(ProcessSignal.sigkill);
    unawaited(_stdoutSub?.cancel());
    unawaited(_stderrSub?.cancel());
    super.dispose();
  }
}
