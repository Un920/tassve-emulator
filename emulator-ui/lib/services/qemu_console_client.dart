import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// The 6 physical hardware buttons on the Samsung Galaxy Mini Plus (GT-S5570I)
/// mapped to verified QEMU1 `event codes EV_KEY` names and API 15 keycodes.
enum HardwareButton {
  power(
    label: 'Power',
    evKeyName: 'KEY_POWER',
    linuxCode: 116,
    androidKeyCode: 26,
  ),
  volumeUp(
    label: 'Volume Up',
    evKeyName: 'KEY_VOLUMEUP',
    linuxCode: 115,
    androidKeyCode: 24,
  ),
  volumeDown(
    label: 'Volume Down',
    evKeyName: 'KEY_VOLUMEDOWN',
    linuxCode: 114,
    androidKeyCode: 25,
  ),
  menu(
    label: 'Menu',
    evKeyName: 'KEY_MENU',
    linuxCode: 139,
    androidKeyCode: 82,
  ),
  home(
    label: 'Home',
    evKeyName: 'KEY_HOME',
    linuxCode: 102,
    androidKeyCode: 3,
  ),
  back(
    label: 'Back',
    evKeyName: 'KEY_BACK',
    linuxCode: 158,
    androidKeyCode: 4,
  );

  const HardwareButton({
    required this.label,
    required this.evKeyName,
    required this.linuxCode,
    required this.androidKeyCode,
  });

  final String label;
  final String evKeyName;
  final int linuxCode;
  final int androidKeyCode;
}

/// Parsed response from a single QEMU1 Android Console command.
class QemuConsoleResponse {
  const QemuConsoleResponse({
    required this.ok,
    required this.lines,
    this.errorMessage,
    this.latency = Duration.zero,
  });

  final bool ok;
  final List<String> lines;
  final String? errorMessage;
  final Duration latency;

  String get body => lines.join('\n').trim();
}

/// Pure formatting and parsing helpers for the QEMU1 Android Console protocol.
class QemuConsoleProtocol {
  const QemuConsoleProtocol._();

  /// QEMU1 `event codes EV_SYN` defines no string aliases; numeric `0:0` is
  /// verified to return `OK` on Emulator 28.0.25.
  static const String syncReportEvent = 'EV_SYN:0:0';

  /// Verified GT-S5570I touchscreen dimensions on `/dev/input/event0`.
  static const int screenWidth = 240;
  static const int screenHeight = 320;

  static int clampTouchX(int x) => x.clamp(0, screenWidth - 1);
  static int clampTouchY(int y) => y.clamp(0, screenHeight - 1);

  static String formatKeyEvent(
    HardwareButton button, {
    required bool pressed,
  }) {
    final value = pressed ? 1 : 0;
    return 'event send EV_KEY:${button.evKeyName}:$value $syncReportEvent';
  }

  /// Verified QEMU1 touch-down sequence (`BTN_TOUCH:1` + `ABS_X`/`ABS_Y`).
  static String formatTouchDown(int x, int y) {
    final cx = clampTouchX(x);
    final cy = clampTouchY(y);
    return 'event send EV_ABS:ABS_X:$cx EV_ABS:ABS_Y:$cy '
        'EV_KEY:BTN_TOUCH:1 $syncReportEvent';
  }

  /// Verified QEMU1 touch-move sequence (`ABS_X`/`ABS_Y` + sync report).
  static String formatTouchMove(int x, int y) {
    final cx = clampTouchX(x);
    final cy = clampTouchY(y);
    return 'event send EV_ABS:ABS_X:$cx EV_ABS:ABS_Y:$cy $syncReportEvent';
  }

  /// Verified QEMU1 touch-up sequence (`ABS_X`/`ABS_Y` + `BTN_TOUCH:0`).
  static String formatTouchUp(int x, int y) {
    final cx = clampTouchX(x);
    final cy = clampTouchY(y);
    return 'event send EV_ABS:ABS_X:$cx EV_ABS:ABS_Y:$cy '
        'EV_KEY:BTN_TOUCH:0 $syncReportEvent';
  }

  static bool requiresAuth(String banner) {
    return banner.contains('Authentication required');
  }

  static QemuConsoleResponse parseResponse(
    String raw, {
    Duration latency = Duration.zero,
  }) {
    final normalized = raw.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    final allLines = normalized
        .split('\n')
        .map((line) => line.trimRight())
        .where((line) => line.isNotEmpty)
        .toList();

    if (allLines.isEmpty) {
      return QemuConsoleResponse(
        ok: false,
        lines: const <String>[],
        errorMessage: 'Empty console response',
        latency: latency,
      );
    }

    final last = allLines.last.trim();
    if (last == 'OK') {
      return QemuConsoleResponse(
        ok: true,
        lines: allLines.sublist(0, allLines.length - 1),
        latency: latency,
      );
    }
    if (last.startsWith('KO:')) {
      return QemuConsoleResponse(
        ok: false,
        lines: allLines.sublist(0, allLines.length - 1),
        errorMessage: last.substring(3).trim(),
        latency: latency,
      );
    }
    if (last.startsWith('KO')) {
      return QemuConsoleResponse(
        ok: false,
        lines: allLines.sublist(0, allLines.length - 1),
        errorMessage: last,
        latency: latency,
      );
    }

    return QemuConsoleResponse(
      ok: true,
      lines: allLines,
      latency: latency,
    );
  }
}

typedef ConsoleTokenLoader = Future<String?> Function();

/// Persistent async TCP client for the QEMU1 Android Console (port 5554).
///
/// Reads `%USERPROFILE%\.emulator_console_auth_token` silently in memory when
/// authentication is requested and never logs or surfaces the token value.
class QemuConsoleClient {
  QemuConsoleClient({
    this.host = '127.0.0.1',
    this.port = 5554,
    this.connectTimeout = const Duration(seconds: 2),
    this.commandTimeout = const Duration(seconds: 3),
    ConsoleTokenLoader? tokenLoader,
  }) : _tokenLoader = tokenLoader ?? _defaultTokenLoader;

  final String host;
  final int port;
  final Duration connectTimeout;
  final Duration commandTimeout;
  final ConsoleTokenLoader _tokenLoader;

  Socket? _socket;
  StreamSubscription<List<int>>? _subscription;
  String _buffer = '';
  bool _isConnected = false;
  bool _disposed = false;
  Completer<void>? _bufferSignal;
  Future<void> _serialQueue = Future<void>.value();

  bool get isConnected => _isConnected && _socket != null;

  static Future<String?> _defaultTokenLoader() async {
    final userProfile = Platform.environment['USERPROFILE'];
    if (userProfile == null || userProfile.isEmpty) {
      return null;
    }
    final tokenFile = File(
      '$userProfile${Platform.pathSeparator}.emulator_console_auth_token',
    );
    if (!await tokenFile.exists()) {
      return null;
    }
    final content = (await tokenFile.readAsString()).trim();
    return content.isEmpty ? null : content;
  }

  Future<T> _enqueue<T>(Future<T> Function() action) {
    final completer = Completer<T>();
    _serialQueue = _serialQueue.then((_) async {
      try {
        completer.complete(await action());
      } catch (error, stackTrace) {
        completer.completeError(error, stackTrace);
      }
    });
    return completer.future;
  }

  Future<void> connect() {
    return _enqueue(_connectUnlocked);
  }

  Future<void> _connectUnlocked() async {
    if (_disposed) {
      throw StateError('QemuConsoleClient is disposed');
    }
    if (isConnected) {
      return;
    }

    await _closeSocketUnlocked();
    final socket = await Socket.connect(
      host,
      port,
      timeout: connectTimeout,
    );
    socket.setOption(SocketOption.tcpNoDelay, true);
    _socket = socket;
    _isConnected = true;
    _buffer = '';

    _subscription = socket.listen(
      (chunk) {
        _buffer += ascii.decode(chunk, allowInvalid: true);
        _wakeBufferWaiter();
      },
      onError: (_) {
        _isConnected = false;
        _wakeBufferWaiter();
      },
      onDone: () {
        _isConnected = false;
        _wakeBufferWaiter();
      },
      cancelOnError: true,
    );

    final banner = await _readBannerUnlocked();
    if (QemuConsoleProtocol.requiresAuth(banner)) {
      final token = await _tokenLoader();
      if (token == null || token.isEmpty) {
        await _closeSocketUnlocked();
        throw StateError(
          'Console authentication required, but auth token file is missing '
          'or empty.',
        );
      }
      final authResponse = await _sendCommandUnlocked(
        'auth $token',
        redactError: true,
      );
      if (!authResponse.ok) {
        await _closeSocketUnlocked();
        throw StateError(
          'Console authentication failed '
          '(${authResponse.errorMessage ?? 'rejected'}).',
        );
      }
    }
  }

  Future<void> disconnect() {
    return _enqueue(_closeSocketUnlocked);
  }

  Future<void> dispose() async {
    _disposed = true;
    await disconnect();
  }

  Future<QemuConsoleResponse> sendCommand(String command) {
    return _enqueue(() async {
      if (!isConnected) {
        await _connectUnlocked();
      }
      try {
        return await _sendCommandUnlocked(command);
      } on SocketException {
        await _closeSocketUnlocked();
        await _connectUnlocked();
        return _sendCommandUnlocked(command);
      }
    });
  }

  Future<QemuConsoleResponse> avdStatus() => sendCommand('avd status');

  Future<QemuConsoleResponse> kill() => sendCommand('kill');

  Future<QemuConsoleResponse> sendKeyDown(HardwareButton button) {
    return sendCommand(
      QemuConsoleProtocol.formatKeyEvent(button, pressed: true),
    );
  }

  Future<QemuConsoleResponse> sendKeyUp(HardwareButton button) {
    return sendCommand(
      QemuConsoleProtocol.formatKeyEvent(button, pressed: false),
    );
  }

  Future<QemuConsoleResponse> touchDown(int x, int y) {
    return sendCommand(QemuConsoleProtocol.formatTouchDown(x, y));
  }

  Future<QemuConsoleResponse> touchMove(int x, int y) {
    return sendCommand(QemuConsoleProtocol.formatTouchMove(x, y));
  }

  Future<QemuConsoleResponse> touchUp(int x, int y) {
    return sendCommand(QemuConsoleProtocol.formatTouchUp(x, y));
  }

  Future<QemuConsoleResponse> pressButton(
    HardwareButton button, {
    Duration holdDuration = const Duration(milliseconds: 60),
  }) async {
    final down = await sendKeyDown(button);
    if (!down.ok) {
      return down;
    }
    await Future<void>.delayed(holdDuration);
    return sendKeyUp(button);
  }

  Future<QemuConsoleResponse> _sendCommandUnlocked(
    String command, {
    bool redactError = false,
  }) async {
    final socket = _socket;
    if (socket == null || !_isConnected) {
      return const QemuConsoleResponse(
        ok: false,
        lines: <String>[],
        errorMessage: 'Console socket not connected',
      );
    }

    _buffer = '';
    final stopwatch = Stopwatch()..start();
    try {
      socket.write('$command\r\n');
      await socket.flush();
    } catch (error) {
      await _closeSocketUnlocked();
      return QemuConsoleResponse(
        ok: false,
        lines: const <String>[],
        errorMessage: redactError ? 'Console write failed' : error.toString(),
        latency: stopwatch.elapsed,
      );
    }

    try {
      final raw = await _readUntilTerminatorUnlocked(
        commandTimeout,
        allowBannerPrompt: false,
      );
      stopwatch.stop();
      return QemuConsoleProtocol.parseResponse(raw, latency: stopwatch.elapsed);
    } on TimeoutException {
      stopwatch.stop();
      return QemuConsoleResponse(
        ok: false,
        lines: const <String>[],
        errorMessage: 'Console command timed out after '
            '${commandTimeout.inMilliseconds} ms',
        latency: stopwatch.elapsed,
      );
    }
  }

  Future<String> _readBannerUnlocked() async {
    try {
      return await _readUntilTerminatorUnlocked(
        connectTimeout,
        allowBannerPrompt: true,
      );
    } on TimeoutException {
      final snapshot = _buffer;
      _buffer = '';
      return snapshot;
    }
  }

  Future<String> _readUntilTerminatorUnlocked(
    Duration timeout, {
    required bool allowBannerPrompt,
  }) async {
    final deadline = DateTime.now().add(timeout);
    while (true) {
      if (_hasCompleteResponse(_buffer, allowBannerPrompt: allowBannerPrompt)) {
        final result = _buffer;
        _buffer = '';
        return result;
      }
      if (!_isConnected) {
        final result = _buffer;
        _buffer = '';
        return result;
      }
      final remaining = deadline.difference(DateTime.now());
      if (remaining.isNegative || remaining == Duration.zero) {
        throw TimeoutException('Timed out waiting for QEMU console response');
      }
      final waiter = _bufferSignal = Completer<void>();
      await waiter.future.timeout(remaining);
    }
  }

  bool _hasCompleteResponse(
    String text, {
    required bool allowBannerPrompt,
  }) {
    if (text.isEmpty) {
      return false;
    }
    final normalized = text.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    if (allowBannerPrompt &&
        normalized.contains('Authentication required') &&
        normalized.contains("type 'help' for a list of commands")) {
      return true;
    }
    final lines = normalized.split('\n');
    if (!normalized.endsWith('\n')) {
      return false;
    }
    for (var i = lines.length - 1; i >= 0; i--) {
      final line = lines[i].trim();
      if (line.isEmpty) {
        continue;
      }
      return line == 'OK' || line.startsWith('KO:') || line == 'KO';
    }
    return false;
  }

  void _wakeBufferWaiter() {
    final signal = _bufferSignal;
    _bufferSignal = null;
    if (signal != null && !signal.isCompleted) {
      signal.complete();
    }
  }

  Future<void> _closeSocketUnlocked() async {
    _isConnected = false;
    final sub = _subscription;
    _subscription = null;
    final socket = _socket;
    _socket = null;
    _buffer = '';
    _wakeBufferWaiter();
    await sub?.cancel();
    if (socket != null) {
      try {
        await socket.close();
      } catch (_) {
        socket.destroy();
      }
    }
  }
}
