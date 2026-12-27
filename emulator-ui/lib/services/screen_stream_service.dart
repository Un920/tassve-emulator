import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';

/// Lifecycle states for the live ADB framebuffer screen stream.
enum ScreenStreamStatus {
  idle,
  connecting,
  streaming,
  reconnecting,
  error;

  String get label {
    switch (this) {
      case ScreenStreamStatus.idle:
        return 'Idle';
      case ScreenStreamStatus.connecting:
        return 'Connecting';
      case ScreenStreamStatus.streaming:
        return 'Live';
      case ScreenStreamStatus.reconnecting:
        return 'Reconnecting';
      case ScreenStreamStatus.error:
        return 'Error';
    }
  }
}

/// Parsed binary `fbinfo` header returned by ADB's `framebuffer:` service.
class AdbFramebufferHeader {
  const AdbFramebufferHeader({
    required this.version,
    required this.bpp,
    required this.size,
    required this.width,
    required this.height,
    required this.redOffset,
    required this.redLength,
    required this.blueOffset,
    required this.blueLength,
    required this.greenOffset,
    required this.greenLength,
    required this.alphaOffset,
    required this.alphaLength,
    this.colorSpace = 0,
  });

  final int version;
  final int bpp;
  final int size;
  final int width;
  final int height;
  final int redOffset;
  final int redLength;
  final int blueOffset;
  final int blueLength;
  final int greenOffset;
  final int greenLength;
  final int alphaOffset;
  final int alphaLength;
  final int colorSpace;

  String get pixelFormatLabel {
    if (bpp == 16 &&
        redOffset == 11 &&
        redLength == 5 &&
        greenOffset == 5 &&
        greenLength == 6 &&
        blueOffset == 0 &&
        blueLength == 5) {
      return 'RGB565';
    }
    if (bpp == 32 &&
        redOffset == 0 &&
        redLength == 8 &&
        greenOffset == 8 &&
        greenLength == 8 &&
        blueOffset == 16 &&
        blueLength == 8) {
      return 'RGBA8888';
    }
    if (bpp == 32 &&
        blueOffset == 0 &&
        blueLength == 8 &&
        greenOffset == 8 &&
        greenLength == 8 &&
        redOffset == 16 &&
        redLength == 8) {
      return 'BGRA8888';
    }
    return '${bpp}bpp';
  }

  @override
  String toString() {
    return 'AdbFramebufferHeader(v$version, ${width}x$height, $pixelFormatLabel, '
        'size=$size, R:$redOffset/$redLength G:$greenOffset/$greenLength '
        'B:$blueOffset/$blueLength A:$alphaOffset/$alphaLength)';
  }
}

/// Live performance metrics tracked by [ScreenStreamSource].
class ScreenStreamMetrics {
  const ScreenStreamMetrics({
    required this.fps,
    required this.lastDecodeMs,
    required this.lastCaptureMs,
    required this.width,
    required this.height,
    required this.pixelFormat,
    required this.framesCaptured,
    required this.framesDecoded,
    required this.framesSkipped,
  });

  final double fps;
  final double lastDecodeMs;
  final double lastCaptureMs;
  final int width;
  final int height;
  final String pixelFormat;
  final int framesCaptured;
  final int framesDecoded;
  final int framesSkipped;

  static const empty = ScreenStreamMetrics(
    fps: 0,
    lastDecodeMs: 0,
    lastCaptureMs: 0,
    width: 0,
    height: 0,
    pixelFormat: '',
    framesCaptured: 0,
    framesDecoded: 0,
    framesSkipped: 0,
  );
}

/// Pure protocol helpers for ADB's length-prefixed TCP server (port 5037)
/// and the `framebuffer:` binary image format.
class AdbFramebufferProtocol {
  const AdbFramebufferProtocol._();

  /// Encodes an ADB smart-socket request with a 4-char lowercase hex length.
  static Uint8List formatRequest(String payload) {
    final body = ascii.encode(payload);
    final hexLen = body.length.toRadixString(16).padLeft(4, '0');
    final out = Uint8List(4 + body.length);
    for (var i = 0; i < 4; i++) {
      out[i] = hexLen.codeUnitAt(i);
    }
    out.setRange(4, out.length, body);
    return out;
  }

  /// Total binary header size (including the 4-byte `version` field).
  static int headerLengthForVersion(int version) {
    switch (version) {
      case 16:
        return 16;
      case 1:
        return 52;
      case 2:
        return 56;
      default:
        throw FormatException('Unsupported ADB framebuffer version: $version');
    }
  }

  /// Parses a little-endian `fbinfo` header from raw bytes.
  static AdbFramebufferHeader parseHeader(Uint8List bytes) {
    if (bytes.length < 4) {
      throw const FormatException('Framebuffer header shorter than 4 bytes');
    }
    final data = ByteData.sublistView(bytes);
    final version = data.getUint32(0, Endian.little);
    final expectedLen = headerLengthForVersion(version);
    if (bytes.length < expectedLen) {
      throw FormatException(
        'Framebuffer v$version header truncated: got ${bytes.length}, '
        'expected $expectedLen bytes',
      );
    }

    late final AdbFramebufferHeader header;
    if (version == 16) {
      header = AdbFramebufferHeader(
        version: version,
        bpp: 16,
        size: data.getUint32(4, Endian.little),
        width: data.getUint32(8, Endian.little),
        height: data.getUint32(12, Endian.little),
        redOffset: 11,
        redLength: 5,
        greenOffset: 5,
        greenLength: 6,
        blueOffset: 0,
        blueLength: 5,
        alphaOffset: 0,
        alphaLength: 0,
      );
    } else if (version == 1) {
      header = AdbFramebufferHeader(
        version: version,
        bpp: data.getUint32(4, Endian.little),
        size: data.getUint32(8, Endian.little),
        width: data.getUint32(12, Endian.little),
        height: data.getUint32(16, Endian.little),
        redOffset: data.getUint32(20, Endian.little),
        redLength: data.getUint32(24, Endian.little),
        blueOffset: data.getUint32(28, Endian.little),
        blueLength: data.getUint32(32, Endian.little),
        greenOffset: data.getUint32(36, Endian.little),
        greenLength: data.getUint32(40, Endian.little),
        alphaOffset: data.getUint32(44, Endian.little),
        alphaLength: data.getUint32(48, Endian.little),
      );
    } else {
      header = AdbFramebufferHeader(
        version: version,
        bpp: data.getUint32(4, Endian.little),
        colorSpace: data.getUint32(8, Endian.little),
        size: data.getUint32(12, Endian.little),
        width: data.getUint32(16, Endian.little),
        height: data.getUint32(20, Endian.little),
        redOffset: data.getUint32(24, Endian.little),
        redLength: data.getUint32(28, Endian.little),
        blueOffset: data.getUint32(32, Endian.little),
        blueLength: data.getUint32(36, Endian.little),
        greenOffset: data.getUint32(40, Endian.little),
        greenLength: data.getUint32(44, Endian.little),
        alphaOffset: data.getUint32(48, Endian.little),
        alphaLength: data.getUint32(52, Endian.little),
      );
    }

    if (header.width <= 0 || header.height <= 0 || header.size <= 0) {
      throw FormatException('Invalid framebuffer dimensions: $header');
    }
    if (header.bpp != 16 && header.bpp != 32) {
      throw FormatException('Unsupported framebuffer bpp: ${header.bpp}');
    }
    return header;
  }

  /// Precomputed 65,536-entry RGB565 (LE u16) -> RGBA8888 (LE u32, alpha=255) LUT.
  static final Uint32List rgb565ToRgbaLut = _buildRgb565ToRgbaLut();

  static Uint32List _buildRgb565ToRgbaLut() {
    final lut = Uint32List(65536);
    for (var px = 0; px < 65536; px++) {
      final r5 = (px >> 11) & 0x1F;
      final g6 = (px >> 5) & 0x3F;
      final b5 = px & 0x1F;
      final r = (r5 << 3) | (r5 >> 2);
      final g = (g6 << 2) | (g6 >> 4);
      final b = (b5 << 3) | (b5 >> 2);
      lut[px] = 0xFF000000 | (b << 16) | (g << 8) | r;
    }
    return lut;
  }

  /// Unpacks RGB565 or 32-bit RGBA/BGRA pixels into a reusable RGBA8888 buffer.
  static void unpackToRgba8888({
    required AdbFramebufferHeader header,
    required Uint8List source,
    required Uint8List destination,
  }) {
    final pixelCount = header.width * header.height;
    final requiredDst = pixelCount * 4;
    if (source.length < header.size) {
      throw ArgumentError(
        'Source buffer too small: ${source.length} < ${header.size}',
      );
    }
    if (destination.length < requiredDst) {
      throw ArgumentError(
        'Destination buffer too small: ${destination.length} < $requiredDst',
      );
    }

    final bytesPerPixel = header.bpp ~/ 8;
    final requiredSrc = pixelCount * bytesPerPixel;
    if (source.length < requiredSrc) {
      throw ArgumentError(
        'Source buffer smaller than width*height*bytesPerPixel: '
        '${source.length} < $requiredSrc',
      );
    }

    // Fast path 1: RGB565 little-endian via 65,536-entry Uint32List LUT.
    if (header.bpp == 16 &&
        header.redOffset == 11 &&
        header.redLength == 5 &&
        header.greenOffset == 5 &&
        header.greenLength == 6 &&
        header.blueOffset == 0 &&
        header.blueLength == 5) {
      final lut = rgb565ToRgbaLut;
      if ((destination.offsetInBytes & 3) == 0) {
        final dst32 = Uint32List.view(
          destination.buffer,
          destination.offsetInBytes,
          pixelCount,
        );
        if ((source.offsetInBytes & 1) == 0) {
          final src16 = Uint16List.view(
            source.buffer,
            source.offsetInBytes,
            pixelCount,
          );
          for (var i = 0; i < pixelCount; i++) {
            dst32[i] = lut[src16[i]];
          }
        } else {
          var src = 0;
          for (var i = 0; i < pixelCount; i++) {
            dst32[i] = lut[source[src] | (source[src + 1] << 8)];
            src += 2;
          }
        }
        return;
      }
      var src = 0;
      var dst = 0;
      for (var i = 0; i < pixelCount; i++) {
        final rgba = lut[source[src] | (source[src + 1] << 8)];
        destination[dst] = rgba & 0xFF;
        destination[dst + 1] = (rgba >> 8) & 0xFF;
        destination[dst + 2] = (rgba >> 16) & 0xFF;
        destination[dst + 3] = 255;
        src += 2;
        dst += 4;
      }
      return;
    }

    // Fast path 2: 32-bit RGBA8888 (optional opaque alpha when alphaLength == 0).
    if (header.bpp == 32 &&
        header.redOffset == 0 &&
        header.redLength == 8 &&
        header.greenOffset == 8 &&
        header.greenLength == 8 &&
        header.blueOffset == 16 &&
        header.blueLength == 8) {
      if (header.alphaLength == 8 && header.alphaOffset == 24) {
        destination.setRange(0, requiredDst, source);
      } else {
        var i = 0;
        for (var p = 0; p < pixelCount; p++) {
          destination[i] = source[i];
          destination[i + 1] = source[i + 1];
          destination[i + 2] = source[i + 2];
          destination[i + 3] = 255;
          i += 4;
        }
      }
      return;
    }

    // Fast path 3: 32-bit BGRA8888.
    if (header.bpp == 32 &&
        header.blueOffset == 0 &&
        header.blueLength == 8 &&
        header.greenOffset == 8 &&
        header.greenLength == 8 &&
        header.redOffset == 16 &&
        header.redLength == 8) {
      final hasAlpha = header.alphaLength == 8 && header.alphaOffset == 24;
      var i = 0;
      for (var p = 0; p < pixelCount; p++) {
        destination[i] = source[i + 2];
        destination[i + 1] = source[i + 1];
        destination[i + 2] = source[i];
        destination[i + 3] = hasAlpha ? source[i + 3] : 255;
        i += 4;
      }
      return;
    }

    // Generic bitfield fallback for any other 16/32-bit layout.
    final data = ByteData.sublistView(source);
    final rMask = header.redLength > 0 ? (1 << header.redLength) - 1 : 0;
    final gMask = header.greenLength > 0 ? (1 << header.greenLength) - 1 : 0;
    final bMask = header.blueLength > 0 ? (1 << header.blueLength) - 1 : 0;
    final aMask = header.alphaLength > 0 ? (1 << header.alphaLength) - 1 : 0;

    var dst = 0;
    for (var p = 0; p < pixelCount; p++) {
      final px = header.bpp == 16
          ? data.getUint16(p * 2, Endian.little)
          : data.getUint32(p * 4, Endian.little);
      destination[dst] = _expandChannel(
        (px >> header.redOffset) & rMask,
        header.redLength,
      );
      destination[dst + 1] = _expandChannel(
        (px >> header.greenOffset) & gMask,
        header.greenLength,
      );
      destination[dst + 2] = _expandChannel(
        (px >> header.blueOffset) & bMask,
        header.blueLength,
      );
      destination[dst + 3] = header.alphaLength > 0
          ? _expandChannel(
              (px >> header.alphaOffset) & aMask,
              header.alphaLength,
            )
          : 255;
      dst += 4;
    }
  }

  static int _expandChannel(int value, int bitLength) {
    if (bitLength <= 0) return 0;
    if (bitLength >= 8) return (value >> (bitLength - 8)) & 0xFF;
    final shifted = value << (8 - bitLength);
    final fill = value >> (2 * bitLength - 8).clamp(0, bitLength);
    return (shifted | fill) & 0xFF;
  }

  /// Fast exact byte-buffer equality check using 32-bit word comparisons.
  static bool bytesEqual(Uint8List a, Uint8List b) {
    final len = a.length;
    if (len != b.length) return false;
    if (identical(a, b) || len == 0) return true;

    final wordCount = len >> 2;
    if (a.offsetInBytes % 4 == 0 && b.offsetInBytes % 4 == 0) {
      final wa = Uint32List.view(a.buffer, a.offsetInBytes, wordCount);
      final wb = Uint32List.view(b.buffer, b.offsetInBytes, wordCount);
      for (var i = 0; i < wordCount; i++) {
        if (wa[i] != wb[i]) return false;
      }
      for (var i = wordCount << 2; i < len; i++) {
        if (a[i] != b[i]) return false;
      }
      return true;
    }

    for (var i = 0; i < len; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

typedef FramePixelDecoder = Future<ui.Image> Function(
  Uint8List rgbaBytes,
  int width,
  int height,
);

/// Abstract live video source for the phone viewport.
abstract class ScreenStreamSource extends ChangeNotifier {
  final ValueNotifier<ui.Image?> _frameNotifier = ValueNotifier<ui.Image?>(null);
  final ValueNotifier<bool> _hasFrameNotifier = ValueNotifier<bool>(false);
  final ValueNotifier<String> _statusSummaryNotifier =
      ValueNotifier<String>(ScreenStreamStatus.idle.label);

  String get transportLabel;
  ScreenStreamStatus get status;
  ui.Image? get currentFrame;
  ScreenStreamMetrics get metrics;
  String? get lastError;
  AdbFramebufferHeader? get lastHeader;

  /// Scoped listenable updated only when a new decoded frame arrives or clears.
  /// Drives `CustomPaint(repaint: ...)` with zero parent widget rebuilds.
  ValueListenable<ui.Image?> get frameListenable => _frameNotifier;

  /// Scoped listenable flipping only on `null <-> non-null` frame transitions.
  ValueListenable<bool> get hasFrameListenable => _hasFrameNotifier;

  /// Scoped listenable updated only when status or formatted FPS text changes.
  ValueListenable<String> get statusSummaryListenable => _statusSummaryNotifier;

  @protected
  void publishFrame(ui.Image? frame) {
    final hasFrame = frame != null;
    if (_hasFrameNotifier.value != hasFrame) {
      _hasFrameNotifier.value = hasFrame;
    }
    _frameNotifier.value = frame;
  }

  @protected
  void publishStatusSummary(String summary) {
    if (_statusSummaryNotifier.value != summary) {
      _statusSummaryNotifier.value = summary;
    }
  }

  String formatStatusSummary() {
    return status == ScreenStreamStatus.streaming
        ? '$transportLabel • ${metrics.fps.toStringAsFixed(1)} fps'
        : status.label;
  }

  Future<void> start(String serial);
  Future<void> stop();

  @override
  void dispose() {
    _frameNotifier.dispose();
    _hasFrameNotifier.dispose();
    _statusSummaryNotifier.dispose();
    super.dispose();
  }
}

/// Default Flutter pixel decoder wrapping [ui.decodeImageFromPixels].
Future<ui.Image> defaultFramePixelDecoder(
  Uint8List rgbaBytes,
  int width,
  int height,
) {
  final completer = Completer<ui.Image>();
  ui.decodeImageFromPixels(
    rgbaBytes,
    width,
    height,
    ui.PixelFormat.rgba8888,
    completer.complete,
  );
  return completer.future;
}

/// Pure Dart async TCP client for ADB's native `framebuffer:` service
/// (`127.0.0.1:5037`, `host:transport:<serial>` -> `framebuffer:`).
class AdbFramebufferClient extends ScreenStreamSource {
  AdbFramebufferClient({
    this.host = '127.0.0.1',
    this.port = 5037,
    this.connectTimeout = const Duration(seconds: 3),
    this.readTimeout = const Duration(seconds: 4),
    FramePixelDecoder? pixelDecoder,
  }) : _pixelDecoder = pixelDecoder ?? defaultFramePixelDecoder;

  final String host;
  final int port;
  final Duration connectTimeout;
  final Duration readTimeout;
  final FramePixelDecoder _pixelDecoder;

  ScreenStreamStatus _status = ScreenStreamStatus.idle;
  ui.Image? _currentFrame;
  ScreenStreamMetrics _metrics = ScreenStreamMetrics.empty;
  String? _lastError;
  AdbFramebufferHeader? _lastHeader;

  Uint8List? _rawBuffer;
  Uint8List? _prevRawBuffer;
  Uint8List? _rgbaBuffer;
  bool _hasPrevFrame = false;

  final Queue<int> _captureTimestampsUs = Queue<int>();
  DateTime _lastIdleNotifyAt = DateTime.fromMillisecondsSinceEpoch(0);
  int _framesCaptured = 0;
  int _framesDecoded = 0;
  int _framesSkipped = 0;
  double _lastDecodeMs = 0;
  double _lastCaptureMs = 0;

  Socket? _activeSocket;
  bool _running = false;
  bool _disposed = false;
  int _generation = 0;
  int _consecutiveFailures = 0;

  @override
  String get transportLabel => 'ADB';

  @override
  ScreenStreamStatus get status => _status;

  @override
  ui.Image? get currentFrame => _currentFrame;

  @override
  ScreenStreamMetrics get metrics => _metrics;

  @override
  String? get lastError => _lastError;

  @override
  AdbFramebufferHeader? get lastHeader => _lastHeader;

  void _notify() {
    if (!_disposed) {
      publishStatusSummary(formatStatusSummary());
      notifyListeners();
    }
  }

  void _syncMetrics(AdbFramebufferHeader? header) {
    _metrics = ScreenStreamMetrics(
      fps: _computeFps(),
      lastDecodeMs: _lastDecodeMs,
      lastCaptureMs: _lastCaptureMs,
      width: header?.width ?? _metrics.width,
      height: header?.height ?? _metrics.height,
      pixelFormat: header?.pixelFormatLabel ?? _metrics.pixelFormat,
      framesCaptured: _framesCaptured,
      framesDecoded: _framesDecoded,
      framesSkipped: _framesSkipped,
    );
  }

  double _computeFps() {
    if (_captureTimestampsUs.length < 2) return 0;
    final elapsedUs = _captureTimestampsUs.last - _captureTimestampsUs.first;
    if (elapsedUs <= 0) return 0;
    return (_captureTimestampsUs.length - 1) * 1000000.0 / elapsedUs;
  }

  @override
  Future<void> start(String serial) async {
    if (_disposed) return;
    final gen = ++_generation;
    _running = true;
    _consecutiveFailures = 0;
    _hasPrevFrame = false;
    _captureTimestampsUs.clear();
    _framesCaptured = 0;
    _framesDecoded = 0;
    _framesSkipped = 0;
    _lastDecodeMs = 0;
    _lastCaptureMs = 0;
    _lastError = null;
    _status = ScreenStreamStatus.connecting;
    _syncMetrics(_lastHeader);
    _notify();

    unawaited(_captureLoop(serial, gen));
  }

  @override
  Future<void> stop() async {
    _generation++;
    _running = false;
    _destroyActiveSocket();
    _disposeCurrentFrame();
    _hasPrevFrame = false;
    _captureTimestampsUs.clear();
    _framesCaptured = 0;
    _framesDecoded = 0;
    _framesSkipped = 0;
    _lastDecodeMs = 0;
    _lastCaptureMs = 0;
    _lastError = null;
    _status = ScreenStreamStatus.idle;
    _metrics = ScreenStreamMetrics.empty;
    _notify();
  }

  void _disposeCurrentFrame() {
    final old = _currentFrame;
    _currentFrame = null;
    publishFrame(null);
    old?.dispose();
  }

  void _destroyActiveSocket() {
    final socket = _activeSocket;
    _activeSocket = null;
    socket?.destroy();
  }

  Future<void> _captureLoop(String serial, int gen) async {
    final clock = Stopwatch()..start();

    while (_running && !_disposed && gen == _generation) {
      Socket? socket;
      SocketByteReader? reader;
      final frameStopwatch = Stopwatch()..start();
      try {
        socket = await Socket.connect(host, port, timeout: connectTimeout);
        if (!_running || _disposed || gen != _generation) {
          socket.destroy();
          return;
        }
        socket.setOption(SocketOption.tcpNoDelay, true);
        _activeSocket = socket;
        reader = SocketByteReader(socket);

        await _sendAndExpectOkay(socket, reader, 'host:transport:$serial');
        await _sendAndExpectOkay(socket, reader, 'framebuffer:');

        final verBytes = await reader.readExact(4, readTimeout);
        final version = ByteData.sublistView(verBytes).getUint32(0, Endian.little);
        final totalHeaderLen = AdbFramebufferProtocol.headerLengthForVersion(version);
        final restBytes = await reader.readExact(totalHeaderLen - 4, readTimeout);

        final headerBytes = Uint8List(totalHeaderLen);
        headerBytes.setRange(0, 4, verBytes);
        headerBytes.setRange(4, totalHeaderLen, restBytes);
        final header = AdbFramebufferProtocol.parseHeader(headerBytes);

        _ensureBuffers(header);
        final rawBuf = _rawBuffer!;
        await reader.readExactInto(rawBuf, header.size, readTimeout);

        frameStopwatch.stop();
        _lastCaptureMs = frameStopwatch.elapsedMicroseconds / 1000.0;
        _lastHeader = header;
        _framesCaptured++;
        _captureTimestampsUs.addLast(clock.elapsedMicroseconds);
        while (_captureTimestampsUs.length > 12) {
          _captureTimestampsUs.removeFirst();
        }
        _consecutiveFailures = 0;

        // Cleanly close socket after reading this frame.
        await reader.close();
        reader = null;
        if (identical(_activeSocket, socket)) {
          _activeSocket = null;
        }
        socket.destroy();
        socket = null;

        if (!_running || _disposed || gen != _generation) {
          return;
        }

        // Frame deduplication: skip pixel unpacking & ui.Image decode when idle.
        final prevBuf = _prevRawBuffer!;
        if (_hasPrevFrame && AdbFramebufferProtocol.bytesEqual(rawBuf, prevBuf)) {
          _framesSkipped++;
          _syncMetrics(header);
          final now = DateTime.now();
          if (now.difference(_lastIdleNotifyAt).inMilliseconds >= 500) {
            _lastIdleNotifyAt = now;
            _status = ScreenStreamStatus.streaming;
            _lastError = null;
            _notify();
          }
          continue;
        }

        prevBuf.setRange(0, header.size, rawBuf);
        _hasPrevFrame = true;

        final decodeStopwatch = Stopwatch()..start();
        AdbFramebufferProtocol.unpackToRgba8888(
          header: header,
          source: rawBuf,
          destination: _rgbaBuffer!,
        );
        final newImage = await _pixelDecoder(
          _rgbaBuffer!,
          header.width,
          header.height,
        );
        decodeStopwatch.stop();

        if (!_running || _disposed || gen != _generation) {
          newImage.dispose();
          return;
        }

        // Strict texture hygiene: swap notifier first, then dispose replaced frame.
        final oldImage = _currentFrame;
        _currentFrame = newImage;
        publishFrame(newImage);
        oldImage?.dispose();

        _lastDecodeMs = decodeStopwatch.elapsedMicroseconds / 1000.0;
        _framesDecoded++;
        _lastError = null;
        _status = ScreenStreamStatus.streaming;
        _lastIdleNotifyAt = DateTime.now();
        _syncMetrics(header);
        _notify();
      } catch (error) {
        await reader?.close();
        if (socket != null) {
          if (identical(_activeSocket, socket)) {
            _activeSocket = null;
          }
          socket.destroy();
        }
        if (!_running || _disposed || gen != _generation) {
          return;
        }

        _consecutiveFailures++;
        _lastError = error.toString();
        _status = _consecutiveFailures >= 5
            ? ScreenStreamStatus.error
            : ScreenStreamStatus.reconnecting;
        _syncMetrics(_lastHeader);
        _notify();

        final backoffMs = math.min(300 * _consecutiveFailures, 1500);
        await Future<void>.delayed(Duration(milliseconds: backoffMs));
      }
    }
  }

  void _ensureBuffers(AdbFramebufferHeader header) {
    final rawLen = header.size;
    final rgbaLen = header.width * header.height * 4;
    if (_rawBuffer == null || _rawBuffer!.length != rawLen) {
      _rawBuffer = Uint8List(rawLen);
      _prevRawBuffer = Uint8List(rawLen);
      _hasPrevFrame = false;
    }
    if (_rgbaBuffer == null || _rgbaBuffer!.length != rgbaLen) {
      _rgbaBuffer = Uint8List(rgbaLen);
    }
  }

  Future<void> _sendAndExpectOkay(
    Socket socket,
    SocketByteReader reader,
    String request,
  ) async {
    socket.add(AdbFramebufferProtocol.formatRequest(request));
    await socket.flush();
    final statusBytes = await reader.readExact(4, readTimeout);
    final status = ascii.decode(statusBytes, allowInvalid: true);
    if (status == 'OKAY') {
      return;
    }
    if (status == 'FAIL') {
      final lenBytes = await reader.readExact(4, readTimeout);
      final hexLen = ascii.decode(lenBytes, allowInvalid: true);
      final msgLen = int.tryParse(hexLen, radix: 16) ?? 0;
      final msgBytes = msgLen > 0
          ? await reader.readExact(msgLen, readTimeout)
          : Uint8List(0);
      final msg = utf8.decode(msgBytes, allowMalformed: true);
      throw StateError('ADB FAIL on "$request": $msg');
    }
    throw StateError('Unexpected ADB status "$status" for "$request"');
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    _running = false;
    _destroyActiveSocket();
    _disposeCurrentFrame();
    super.dispose();
  }
}

/// Exact-length async byte reader over a single [Socket] subscription.
class SocketByteReader {
  SocketByteReader(Socket socket) {
    _subscription = socket.listen(
      (chunk) {
        if (chunk.isEmpty) return;
        _chunks.addLast(Uint8List.fromList(chunk));
        _available += chunk.length;
        _wake();
      },
      onError: (Object error) {
        _error = error;
        _done = true;
        _wake();
      },
      onDone: () {
        _done = true;
        _wake();
      },
      cancelOnError: true,
    );
  }

  final Queue<Uint8List> _chunks = Queue<Uint8List>();
  StreamSubscription<Uint8List>? _subscription;
  int _offset = 0;
  int _available = 0;
  bool _done = false;
  Object? _error;
  Completer<void>? _waiter;

  Future<Uint8List> readExact(int count, [Duration? timeout]) async {
    final out = Uint8List(count);
    await readExactInto(out, count, timeout);
    return out;
  }

  Future<void> readExactInto(
    Uint8List target,
    int count, [
    Duration? timeout,
  ]) async {
    if (count == 0) return;
    final deadline = timeout != null ? DateTime.now().add(timeout) : null;
    var written = 0;

    while (written < count) {
      if (_available > 0) {
        final head = _chunks.first;
        final remainInHead = head.length - _offset;
        final toCopy = math.min(remainInHead, count - written);
        target.setRange(written, written + toCopy, head, _offset);
        written += toCopy;
        _offset += toCopy;
        _available -= toCopy;
        if (_offset >= head.length) {
          _chunks.removeFirst();
          _offset = 0;
        }
        continue;
      }

      if (_error != null) {
        throw _error!;
      }
      if (_done) {
        throw StateError('Socket closed after reading $written/$count bytes');
      }

      final waiter = _waiter = Completer<void>();
      if (deadline != null) {
        final remaining = deadline.difference(DateTime.now());
        if (remaining.isNegative || remaining == Duration.zero) {
          _waiter = null;
          throw TimeoutException(
            'Timed out waiting for $count bytes (received $written)',
          );
        }
        await waiter.future.timeout(remaining);
      } else {
        await waiter.future;
      }
    }
  }

  void _wake() {
    final waiter = _waiter;
    _waiter = null;
    if (waiter != null && !waiter.isCompleted) {
      waiter.complete();
    }
  }

  Future<void> close() async {
    _done = true;
    _wake();
    final sub = _subscription;
    _subscription = null;
    await sub?.cancel();
  }
}
