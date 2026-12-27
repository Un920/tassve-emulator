import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import 'checkpoint_service.dart';
import 'logcat_service.dart';
import 'qemu_console_client.dart';
import 'screen_stream_service.dart';
import 'screenshot_service.dart';
import 'slot_service.dart';
import 'telemetry_service.dart';
import 'vnc_screen_stream_client.dart';
import 'workspace_path_resolver.dart';

/// Result of a one-shot ADB utility command (install APK / input text).
class AdbCommandResult {
  const AdbCommandResult({
    required this.ok,
    required this.exitCode,
    required this.stdout,
    required this.stderr,
  });

  final bool ok;
  final int exitCode;
  final String stdout;
  final String stderr;

  String get combinedOutput {
    final s = stdout.trim();
    final e = stderr.trim();
    if (s.isEmpty) return e;
    if (e.isEmpty) return s;
    return '$s\n$e';
  }
}

/// Lifecycle states exposed to the workbench UI.
enum EmulatorState {
  stopped,
  starting,
  booting,
  running,
  stopping,
  error;

  String get label {
    switch (this) {
      case EmulatorState.stopped:
        return 'Stopped';
      case EmulatorState.starting:
        return 'Starting';
      case EmulatorState.booting:
        return 'Booting';
      case EmulatorState.running:
        return 'Running';
      case EmulatorState.stopping:
        return 'Stopping';
      case EmulatorState.error:
        return 'Error';
    }
  }

  bool get isBusy =>
      this == EmulatorState.starting ||
      this == EmulatorState.booting ||
      this == EmulatorState.stopping;
}

/// Decision returned by [EmulatorProcessService.resolveAdbSerialDecision].
class AdbSerialDecision {
  const AdbSerialDecision({
    this.selectedSerial,
    this.shouldConnectTcp = false,
    this.shouldDisconnectTcp = false,
  });

  final String? selectedSerial;
  final bool shouldConnectTcp;
  final bool shouldDisconnectTcp;
}

/// Manages emulator lifecycle via `scripts\launch_emu.ps1` / `stop_emu.ps1`
/// and dispatches hardware key events over the authenticated QEMU1 console.
class EmulatorProcessService extends ChangeNotifier {
  EmulatorProcessService({
    required this.paths,
    this.consolePort = 5554,
    QemuConsoleClient? consoleClient,
    ScreenStreamSource? screenStream,
    TelemetryService? telemetryService,
    LogcatService? logcatService,
    CheckpointService? checkpointService,
    SlotService? slotService,
  })  : _activeSerial = '127.0.0.1:${consolePort + 1}',
        consoleClient = consoleClient ?? QemuConsoleClient(port: consolePort),
        screenStream = screenStream ??
            VncScreenStreamClient(
              port: 5900 + math.max(0, (consolePort - 5554) ~/ 2),
            ),
        telemetryService = telemetryService ??
            TelemetryService(adbExecutablePath: paths.adbExecutablePath),
        logcatService = logcatService ??
            LogcatService(adbExecutablePath: paths.adbExecutablePath),
        checkpointService =
            checkpointService ?? CheckpointService(paths: paths) {
    this.slotService = slotService ??
        SlotService(
          avdDir: paths.avdDir,
          slotsRegistryPath: paths.slotsRegistryPath,
          isEmulatorStopped: () => _state == EmulatorState.stopped,
          onActiveSlotChanged: _handleActiveSlotChanged,
        );
    this.slotService.loadSync();
    final activeAvd = this.slotService.activeSlot.avdName;
    _statusDetail = 'Ready to boot $activeAvd';
    unawaited(this.checkpointService.setActiveAvd(activeAvd));
    unawaited(this.slotService.refreshDiskUsage());
  }

  final WorkspacePaths paths;
  final int consolePort;
  final QemuConsoleClient consoleClient;
  final ScreenStreamSource screenStream;
  final TelemetryService telemetryService;
  final LogcatService logcatService;
  final CheckpointService checkpointService;
  late final SlotService slotService;

  EmulatorState _state = EmulatorState.stopped;
  String _activeSerial;
  String _statusDetail = 'Ready to boot tassve_ics_base';
  String? _lastError;
  Duration? _lastBootDuration;
  DateTime? _runningSince;
  bool _isConsoleReachable = false;
  String? _lastKeyEventSummary;
  String? _lastPingSummary;
  final List<String> _recentEvents = <String>[];

  Timer? _healthTimer;
  DateTime? _adbPortFirstSeenAt;
  DateTime? _lastTcpConnectAttemptAt;
  int _operationGeneration = 0;
  bool _disposed = false;

  EmulatorState get state => _state;
  String get activeSerial => _activeSerial;
  int get adbPort => consolePort + 1;
  int get vncPort => 5900 + math.max(0, (consolePort - 5554) ~/ 2);
  String get statusDetail => _statusDetail;
  String? get lastError => _lastError;
  Duration? get lastBootDuration => _lastBootDuration;
  DateTime? get runningSince => _runningSince;
  bool get isConsoleReachable => _isConsoleReachable;
  String? get lastKeyEventSummary => _lastKeyEventSummary;
  String? get lastPingSummary => _lastPingSummary;
  List<String> get recentEvents => List<String>.unmodifiable(_recentEvents);

  void _notify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  void _recordEvent(String entry) {
    final now = DateTime.now();
    final hh = now.hour.toString().padLeft(2, '0');
    final mm = now.minute.toString().padLeft(2, '0');
    final ss = now.second.toString().padLeft(2, '0');
    _recentEvents.insert(0, '[$hh:$mm:$ss] $entry');
    if (_recentEvents.length > 20) {
      _recentEvents.removeLast();
    }
  }

  void _setState(
    EmulatorState next, {
    String? detail,
    String? error,
  }) {
    final prev = _state;
    _state = next;
    if (detail != null) {
      _statusDetail = detail;
    }
    _lastError = error;

    if (prev != EmulatorState.running && next == EmulatorState.running) {
      _runningSince = DateTime.now();
      unawaited(screenStream.start(_activeSerial));
      unawaited(telemetryService.start(_activeSerial));
      unawaited(logcatService.start(_activeSerial));
    } else if (prev == EmulatorState.running && next != EmulatorState.running) {
      _runningSince = null;
      unawaited(screenStream.stop());
      unawaited(telemetryService.stop());
      unawaited(logcatService.stop());
    }

    _notify();
  }

  void _handleActiveSlotChanged(RomSlot slot) {
    _statusDetail = 'Ready to boot ${slot.avdName}';
    _lastBootDuration = null;
    _lastError = null;
    unawaited(telemetryService.stop());
    _recordEvent('Active slot changed to ${slot.name} (API ${slot.apiLevel})');
    unawaited(checkpointService.setActiveAvd(slot.avdName));
    _notify();
  }

  /// Checks whether the isolated emulator is already running on startup.
  Future<void> syncInitialStatus() async {
    final activeAvd = slotService.activeSlot.avdName;
    try {
      final response = await consoleClient.avdStatus();
      _isConsoleReachable = response.ok;
      if (!response.ok) {
        _setState(EmulatorState.stopped, detail: 'Ready to boot $activeAvd');
        return;
      }
      final serial = await _resolveAdbSerial();
      if (serial != null) {
        _activeSerial = serial;
        final booted = await _isBootCompleted(serial);
        if (booted) {
          _recordEvent('Attached to running emulator ($serial)');
          _setState(EmulatorState.running, detail: 'Connected to $serial');
          _startHealthMonitor();
          return;
        }
      }
      _setState(EmulatorState.booting, detail: 'Console online; waiting for ADB');
      _startHealthMonitor();
    } catch (_) {
      _isConsoleReachable = false;
      _setState(EmulatorState.stopped, detail: 'Ready to boot $activeAvd');
    }
  }

  /// Starts the isolated QEMU1 emulator asynchronously via `scripts\launch_emu.ps1`.
  Future<void> start() async {
    if (_state == EmulatorState.starting ||
        _state == EmulatorState.booting ||
        _state == EmulatorState.running ||
        _state == EmulatorState.stopping) {
      return;
    }

    final activeSlot = slotService.activeSlot;
    final activeAvd = activeSlot.avdName;
    final gen = ++_operationGeneration;
    _stopHealthMonitor();
    _resetSerialProbeState();
    final bootStopwatch = Stopwatch()..start();
    _setState(
      EmulatorState.starting,
      detail: 'Invoking scripts\\launch_emu.ps1 ($activeAvd)...',
    );
    _recordEvent('Launching $activeAvd on port $consolePort');

    try {
      final launchResult = await _runPowerShellScript(
        paths.launchScriptPath,
        args: <String>['-Port', '$consolePort', '-AvdName', activeAvd],
        timeout: const Duration(seconds: 30),
      );
      if (gen != _operationGeneration) {
        return;
      }
      if (launchResult.exitCode != 0) {
        final msg = _firstNonEmpty(
          launchResult.stderr.toString(),
          launchResult.stdout.toString(),
          'launch_emu.ps1 exited with code ${launchResult.exitCode}',
        );
        _recordEvent('Launch failed: $msg');
        _setState(EmulatorState.error, detail: 'Launch failed', error: msg);
        return;
      }

      _setState(
        EmulatorState.booting,
        detail: 'Waiting for QEMU console ($consolePort) & ADB...',
      );

      final deadline = DateTime.now().add(const Duration(seconds: 300));
      while (DateTime.now().isBefore(deadline)) {
        if (gen != _operationGeneration) {
          return;
        }

        if (!_isConsoleReachable) {
          try {
            final status = await consoleClient.avdStatus();
            if (status.ok) {
              _isConsoleReachable = true;
              _recordEvent('QEMU console $consolePort authenticated');
              _notify();
            }
          } catch (_) {
            // Still starting up.
          }
        }

        final serial = await _resolveAdbSerial();
        if (serial != null) {
          _activeSerial = serial;
          final booted = await _isBootCompleted(serial);
          if (booted) {
            bootStopwatch.stop();
            _lastBootDuration = bootStopwatch.elapsed;
            final secs = (bootStopwatch.elapsedMilliseconds / 1000)
                .toStringAsFixed(1);
            _recordEvent('Boot completed in ${secs}s ($serial)');
            _setState(
              EmulatorState.running,
              detail: 'Booted in ${secs}s • $serial',
            );
            _startHealthMonitor();
            return;
          }
          _setState(
            EmulatorState.booting,
            detail: 'ADB online ($serial); waiting for sys.boot_completed...',
          );
        }

        await Future<void>.delayed(const Duration(milliseconds: 1500));
      }

      if (gen != _operationGeneration) {
        return;
      }
      _recordEvent('Boot timed out after 300s');
      _setState(
        EmulatorState.error,
        detail: 'Boot timed out',
        error: 'Emulator did not report sys.boot_completed=1 within 300s.',
      );
    } catch (error) {
      if (gen != _operationGeneration) {
        return;
      }
      _recordEvent('Start error: $error');
      _setState(
        EmulatorState.error,
        detail: 'Start error',
        error: error.toString(),
      );
    }
  }

  /// Stops the isolated emulator gracefully via `scripts\stop_emu.ps1`.
  Future<void> stop() async {
    if (_state == EmulatorState.stopping) {
      return;
    }

    final gen = ++_operationGeneration;
    _stopHealthMonitor();
    _resetSerialProbeState();
    _setState(EmulatorState.stopping, detail: 'Stopping emulator cleanly...');
    _recordEvent('Stopping emulator on port $consolePort');

    try {
      await screenStream.stop();
      await telemetryService.stop();
      await logcatService.stop();
      await consoleClient.disconnect();
      _isConsoleReachable = false;

      final result = await _runPowerShellScript(
        paths.stopScriptPath,
        args: <String>['-Port', '$consolePort'],
        timeout: const Duration(seconds: 35),
      );
      if (gen != _operationGeneration) {
        return;
      }
      if (result.exitCode != 0) {
        final msg = _firstNonEmpty(
          result.stderr.toString(),
          result.stdout.toString(),
          'stop_emu.ps1 exited with code ${result.exitCode}',
        );
        _recordEvent('Stop warning: $msg');
        _setState(EmulatorState.error, detail: 'Stop failed', error: msg);
        return;
      }

      _recordEvent('Emulator stopped cleanly');
      _setState(EmulatorState.stopped, detail: 'Stopped cleanly');
    } catch (error) {
      if (gen != _operationGeneration) {
        return;
      }
      _recordEvent('Stop error: $error');
      _setState(
        EmulatorState.error,
        detail: 'Stop error',
        error: error.toString(),
      );
    }
  }

  /// Cleanly stops and restarts the emulator.
  Future<void> restart() async {
    await stop();
    if (_state == EmulatorState.error) {
      return;
    }
    await Future<void>.delayed(const Duration(milliseconds: 300));
    await start();
  }

  /// Sends `avd status` to the QEMU1 console and records the response.
  Future<QemuConsoleResponse> pingConsole() async {
    try {
      final response = await consoleClient.avdStatus();
      _isConsoleReachable = response.ok;
      final ms = response.latency.inMilliseconds;
      if (response.ok) {
        final body = response.body.isEmpty ? 'OK' : response.body;
        _lastPingSummary = 'OK ($ms ms): $body';
        _recordEvent('Console ping OK ($ms ms) — $body');
      } else {
        final err = response.errorMessage ?? 'KO';
        _lastPingSummary = 'Error ($ms ms): $err';
        _recordEvent('Console ping failed ($ms ms) — $err');
      }
      _notify();
      return response;
    } catch (error) {
      _isConsoleReachable = false;
      _lastPingSummary = 'Offline: $error';
      _recordEvent('Console ping error: $error');
      _notify();
      return QemuConsoleResponse(
        ok: false,
        lines: const <String>[],
        errorMessage: error.toString(),
      );
    }
  }

  /// Dispatches a press (`pressed: true`) or release (`pressed: false`)
  /// event for one of the 6 GT-S5570I hardware buttons over QEMU1 console.
  Future<void> sendHardwareKey(
    HardwareButton button, {
    required bool pressed,
  }) async {
    final action = pressed ? 'DOWN' : 'UP';
    try {
      final response = pressed
          ? await consoleClient.sendKeyDown(button)
          : await consoleClient.sendKeyUp(button);
      _isConsoleReachable = response.ok;
      final ms = response.latency.inMilliseconds;
      if (response.ok) {
        _lastKeyEventSummary =
            '${button.label} $action (${button.evKeyName}) • OK ($ms ms)';
        _recordEvent('${button.label} $action -> ${button.evKeyName} OK');
      } else {
        _lastKeyEventSummary =
            '${button.label} $action failed: ${response.errorMessage ?? 'KO'}';
        _recordEvent(
          '${button.label} $action failed: ${response.errorMessage ?? 'KO'}',
        );
      }
    } catch (error) {
      _isConsoleReachable = false;
      _lastKeyEventSummary = '${button.label} $action failed: console offline';
      _recordEvent('${button.label} $action error: $error');
    }
    _notify();
  }

  /// Dispatches a touch-down event to QEMU1 console port 5554.
  Future<void> sendTouchDown(int x, int y) async {
    if (_state != EmulatorState.running) return;
    try {
      final response = await consoleClient.touchDown(x, y);
      if (!response.ok) {
        _isConsoleReachable = false;
      }
    } catch (_) {
      _isConsoleReachable = false;
    }
  }

  /// Dispatches a touch-move event to QEMU1 console port 5554 without
  /// triggering shell-wide UI rebuilds.
  Future<void> sendTouchMove(int x, int y) async {
    if (_state != EmulatorState.running) return;
    try {
      final response = await consoleClient.touchMove(x, y);
      if (!response.ok) {
        _isConsoleReachable = false;
      }
    } catch (_) {
      _isConsoleReachable = false;
    }
  }

  /// Dispatches a touch-up event to QEMU1 console port 5554.
  Future<void> sendTouchUp(int x, int y) async {
    if (_state != EmulatorState.running) return;
    try {
      final response = await consoleClient.touchUp(x, y);
      if (!response.ok) {
        _isConsoleReachable = false;
      }
    } catch (_) {
      _isConsoleReachable = false;
    }
  }

  /// Captures the active live [ui.Image] directly to a PNG file in
  /// `..\artifacts\screenshots\`.
  Future<File> captureScreenshot() async {
    final frame = screenStream.currentFrame;
    if (frame == null) {
      throw StateError('No live screen frame available to capture.');
    }
    final file = await ScreenshotService.saveImageAsPng(
      image: frame,
      screenshotsDir: paths.screenshotsDir,
    );
    final sep = Platform.pathSeparator;
    final name = file.path.split(sep).last;
    _recordEvent('Saved screenshot: $name');
    _notify();
    return file;
  }

  /// Escapes ASCII text for `adb -s <serial> shell input text`.
  static String escapeAdbInputText(String text) {
    final buf = StringBuffer();
    for (var i = 0; i < text.length; i++) {
      final ch = text[i];
      if (ch == ' ') {
        buf.write('%s');
      } else if (r'\"' "'&;|<>()\$`*?~#".contains(ch)) {
        buf.write('\\');
        buf.write(ch);
      } else {
        buf.write(ch);
      }
    }
    return buf.toString();
  }

  /// Installs a local `.apk` on the active emulator via `adb -s <serial> install -r`.
  Future<AdbCommandResult> installApk(String rawPath) async {
    final apkPath = rawPath.trim().replaceAll('"', '');
    if (_state != EmulatorState.running) {
      return const AdbCommandResult(
        ok: false,
        exitCode: -1,
        stdout: '',
        stderr: 'Emulator must be Running before installing an APK.',
      );
    }
    if (apkPath.isEmpty || !apkPath.toLowerCase().endsWith('.apk')) {
      return const AdbCommandResult(
        ok: false,
        exitCode: -1,
        stdout: '',
        stderr: 'Select a valid .apk file path.',
      );
    }
    if (!await File(apkPath).exists()) {
      return AdbCommandResult(
        ok: false,
        exitCode: -1,
        stdout: '',
        stderr: 'File not found: $apkPath',
      );
    }

    try {
      final res = await Process.run(
        paths.adbExecutablePath,
        <String>['-s', _activeSerial, 'install', '-r', apkPath],
        runInShell: false,
      ).timeout(const Duration(seconds: 90));
      final out = res.stdout.toString();
      final err = res.stderr.toString();
      final ok = res.exitCode == 0 && !out.contains('Failure [');
      final name = apkPath.split(Platform.pathSeparator).last;
      _recordEvent(ok ? 'Installed APK: $name' : 'APK install failed: $name');
      _notify();
      return AdbCommandResult(
        ok: ok,
        exitCode: res.exitCode,
        stdout: out,
        stderr: err,
      );
    } catch (error) {
      return AdbCommandResult(
        ok: false,
        exitCode: -1,
        stdout: '',
        stderr: error.toString(),
      );
    }
  }

  /// Sends escaped ASCII text to the focused Android input field.
  Future<AdbCommandResult> sendInputText(String text) async {
    if (_state != EmulatorState.running) {
      return const AdbCommandResult(
        ok: false,
        exitCode: -1,
        stdout: '',
        stderr: 'Emulator must be Running to send text.',
      );
    }
    if (text.isEmpty) {
      return const AdbCommandResult(
        ok: false,
        exitCode: -1,
        stdout: '',
        stderr: 'Text cannot be empty.',
      );
    }

    try {
      final escaped = escapeAdbInputText(text);
      final res = await Process.run(
        paths.adbExecutablePath,
        <String>['-s', _activeSerial, 'shell', 'input', 'text', escaped],
        runInShell: false,
      ).timeout(const Duration(seconds: 10));
      final ok = res.exitCode == 0;
      _recordEvent(ok ? 'Sent input text (${text.length} chars)' : 'Send text failed');
      _notify();
      return AdbCommandResult(
        ok: ok,
        exitCode: res.exitCode,
        stdout: res.stdout.toString(),
        stderr: res.stderr.toString(),
      );
    } catch (error) {
      return AdbCommandResult(
        ok: false,
        exitCode: -1,
        stdout: '',
        stderr: error.toString(),
      );
    }
  }

  /// Opens a native Windows file picker for `.apk` selection (zero pub packages).
  Future<String?> pickLocalApkPath() async {
    try {
      final res = await Process.run(
        'powershell.exe',
        const <String>[
          '-NoProfile',
          '-Sta',
          '-Command',
          'Add-Type -AssemblyName System.Windows.Forms; '
              '\$d = New-Object System.Windows.Forms.OpenFileDialog; '
              '\$d.Filter = "Android Package (*.apk)|*.apk|All files (*.*)|*.*"; '
              '\$d.Title = "Select APK to Install"; '
              'if (\$d.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) { '
              'Write-Output \$d.FileName }',
        ],
        runInShell: false,
      ).timeout(const Duration(seconds: 60));
      if (res.exitCode != 0) return null;
      final selected = res.stdout.toString().trim();
      return selected.isEmpty ? null : selected;
    } catch (_) {
      return null;
    }
  }

  /// Ensures closing the workbench never leaves orphaned emulator processes.
  Future<void> shutdownForExit() async {
    _stopHealthMonitor();
    await screenStream.stop();
    await telemetryService.stop();
    await logcatService.stop();
    if (_state == EmulatorState.starting ||
        _state == EmulatorState.booting ||
        _state == EmulatorState.running) {
      await stop();
    } else {
      await consoleClient.disconnect();
    }
  }

  void _startHealthMonitor() {
    _stopHealthMonitor();
    _healthTimer = Timer.periodic(const Duration(seconds: 5), (_) async {
      if (_disposed || _state != EmulatorState.running) {
        return;
      }
      try {
        final response = await consoleClient.avdStatus();
        if (!response.ok) {
          _isConsoleReachable = false;
          _stopHealthMonitor();
          _recordEvent('Emulator disconnected externally');
          _setState(EmulatorState.stopped, detail: 'Emulator disconnected');
        }
      } catch (_) {
        _isConsoleReachable = false;
        _stopHealthMonitor();
        _recordEvent('Emulator console lost');
        _setState(EmulatorState.stopped, detail: 'Emulator disconnected');
      }
    });
  }

  void _stopHealthMonitor() {
    _healthTimer?.cancel();
    _healthTimer = null;
  }

  void _resetSerialProbeState() {
    _adbPortFirstSeenAt = null;
    _lastTcpConnectAttemptAt = null;
  }

  /// Pure decision helper implementing the single-serial ADB policy:
  /// 1. Prefer `emulator-<port>` when `device` (and disconnect duplicate TCP).
  /// 2. If `emulator-<port>` is present in any other state (`offline`, etc.),
  ///    wait without invoking `adb connect 127.0.0.1:<port+1>`.
  /// 3. Reuse `127.0.0.1:<port+1>` if already `device`.
  /// 4. Only connect TCP fallback when `emulator-<port>` is absent and TCP
  ///    port has remained open for >= 10 seconds (throttled to 10s intervals).
  static AdbSerialDecision resolveAdbSerialDecision(
    String adbDevicesOutput, {
    required int consolePort,
    required bool tcpPortOpen,
    required Duration? tcpPortOpenDuration,
    Duration? sinceLastConnectAttempt,
  }) {
    final normalized = adbDevicesOutput.replaceAll('\r\n', '\n');
    final preferred = 'emulator-$consolePort';
    final fallback = '127.0.0.1:${consolePort + 1}';

    final preferredOnline = RegExp(
      '^${RegExp.escape(preferred)}\\s+device\$',
      multiLine: true,
    ).hasMatch(normalized);
    final preferredPresent = RegExp(
      '^${RegExp.escape(preferred)}\\b',
      multiLine: true,
    ).hasMatch(normalized);
    final fallbackOnline = RegExp(
      '^${RegExp.escape(fallback)}\\s+device\$',
      multiLine: true,
    ).hasMatch(normalized);
    final fallbackPresent = RegExp(
      '^${RegExp.escape(fallback)}\\b',
      multiLine: true,
    ).hasMatch(normalized);

    if (preferredOnline) {
      return AdbSerialDecision(
        selectedSerial: preferred,
        shouldDisconnectTcp: fallbackPresent,
      );
    }
    if (preferredPresent) {
      return const AdbSerialDecision();
    }
    if (fallbackOnline) {
      return AdbSerialDecision(selectedSerial: fallback);
    }

    const waitThreshold = Duration(seconds: 10);
    final openLongEnough =
        tcpPortOpen && tcpPortOpenDuration != null && tcpPortOpenDuration >= waitThreshold;
    final throttleReady =
        sinceLastConnectAttempt == null || sinceLastConnectAttempt >= waitThreshold;
    if (openLongEnough && throttleReady) {
      return const AdbSerialDecision(shouldConnectTcp: true);
    }
    return const AdbSerialDecision();
  }

  Future<String?> _resolveAdbSerial() async {
    final fallback = '127.0.0.1:$adbPort';
    var devicesOut = await _runAdb(<String>['devices']);
    final preferred = 'emulator-$consolePort';

    final quick = resolveAdbSerialDecision(
      devicesOut,
      consolePort: consolePort,
      tcpPortOpen: false,
      tcpPortOpenDuration: null,
    );
    if (quick.selectedSerial != null) {
      if (quick.shouldDisconnectTcp) {
        await _runAdb(<String>['disconnect', fallback]);
      }
      _resetSerialProbeState();
      return quick.selectedSerial;
    }

    final preferredPresent = RegExp(
      '^${RegExp.escape(preferred)}\\b',
      multiLine: true,
    ).hasMatch(devicesOut.replaceAll('\r\n', '\n'));
    if (preferredPresent) {
      _resetSerialProbeState();
      return null;
    }

    final tcpOpen = await _isTcpPortOpen(adbPort);
    final now = DateTime.now();
    if (tcpOpen) {
      _adbPortFirstSeenAt ??= now;
    } else {
      _adbPortFirstSeenAt = null;
      return null;
    }

    final decision = resolveAdbSerialDecision(
      devicesOut,
      consolePort: consolePort,
      tcpPortOpen: tcpOpen,
      tcpPortOpenDuration: now.difference(_adbPortFirstSeenAt!),
      sinceLastConnectAttempt: _lastTcpConnectAttemptAt == null
          ? null
          : now.difference(_lastTcpConnectAttemptAt!),
    );

    if (decision.shouldConnectTcp) {
      _lastTcpConnectAttemptAt = now;
      await _runAdb(<String>['connect', fallback]);
      devicesOut = await _runAdb(<String>['devices']);
      final post = resolveAdbSerialDecision(
        devicesOut,
        consolePort: consolePort,
        tcpPortOpen: true,
        tcpPortOpenDuration: now.difference(_adbPortFirstSeenAt!),
        sinceLastConnectAttempt: Duration.zero,
      );
      if (post.shouldDisconnectTcp) {
        await _runAdb(<String>['disconnect', fallback]);
      }
      if (post.selectedSerial != null) {
        _resetSerialProbeState();
      }
      return post.selectedSerial;
    }
    return null;
  }

  Future<bool> _isTcpPortOpen(int port) async {
    try {
      final socket = await Socket.connect(
        '127.0.0.1',
        port,
        timeout: const Duration(milliseconds: 300),
      );
      socket.destroy();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> _isBootCompleted(String serial) async {
    final out = await _runAdb(
      <String>['-s', serial, 'shell', 'getprop', 'sys.boot_completed'],
    );
    return out.trim() == '1';
  }

  Future<String> _runAdb(List<String> args) async {
    try {
      final result = await Process.run(
        paths.adbExecutablePath,
        args,
        runInShell: false,
      ).timeout(const Duration(seconds: 6));
      return result.stdout.toString();
    } catch (_) {
      return '';
    }
  }

  Future<ProcessResult> _runPowerShellScript(
    String scriptPath, {
    required List<String> args,
    required Duration timeout,
  }) {
    return Process.run(
      'powershell.exe',
      <String>[
        '-NoProfile',
        '-NonInteractive',
        '-ExecutionPolicy',
        'Bypass',
        '-File',
        scriptPath,
        ...args,
      ],
      workingDirectory: paths.repoRoot,
      runInShell: false,
    ).timeout(timeout);
  }

  String _firstNonEmpty(String a, String b, String fallback) {
    final ta = a.trim();
    if (ta.isNotEmpty) return ta;
    final tb = b.trim();
    if (tb.isNotEmpty) return tb;
    return fallback;
  }

  @override
  void dispose() {
    _disposed = true;
    _operationGeneration++;
    _stopHealthMonitor();
    screenStream.dispose();
    telemetryService.dispose();
    logcatService.dispose();
    checkpointService.dispose();
    slotService.dispose();
    unawaited(consoleClient.dispose());
    super.dispose();
  }
}
