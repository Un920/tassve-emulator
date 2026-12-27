import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'screen_stream_service.dart';

/// Wire descriptor for an RFB 3.8 `PixelFormat`.
class RfbPixelFormat {
  const RfbPixelFormat({
    required this.bitsPerPixel,
    required this.depth,
    required this.bigEndian,
    required this.trueColor,
    required this.redMax,
    required this.greenMax,
    required this.blueMax,
    required this.redShift,
    required this.greenShift,
    required this.blueShift,
  });

  final int bitsPerPixel;
  final int depth;
  final bool bigEndian;
  final bool trueColor;
  final int redMax;
  final int greenMax;
  final int blueMax;
  final int redShift;
  final int greenShift;
  final int blueShift;

  /// Little-endian 32-bit RGBX (`[R, G, B, X]` in memory).
  static const RfbPixelFormat rgbx32Le = RfbPixelFormat(
    bitsPerPixel: 32,
    depth: 24,
    bigEndian: false,
    trueColor: true,
    redMax: 255,
    greenMax: 255,
    blueMax: 255,
    redShift: 0,
    greenShift: 8,
    blueShift: 16,
  );

  /// Little-endian 16-bit RGB565 (QEMU1 goldfish default).
  static const RfbPixelFormat rgb565Le = RfbPixelFormat(
    bitsPerPixel: 16,
    depth: 16,
    bigEndian: false,
    trueColor: true,
    redMax: 31,
    greenMax: 63,
    blueMax: 31,
    redShift: 11,
    greenShift: 5,
    blueShift: 0,
  );
}

/// Parsed prefix of an RFB 3.8 `ServerInit` message (first 24 bytes).
class RfbServerInit {
  const RfbServerInit({
    required this.width,
    required this.height,
    required this.pixelFormat,
    required this.nameLength,
    this.name = '',
  });

  final int width;
  final int height;
  final RfbPixelFormat pixelFormat;
  final int nameLength;
  final String name;
}

/// Parsed 12-byte RFB rectangle header inside a `FramebufferUpdate`.
class RfbRectHeader {
  const RfbRectHeader({
    required this.x,
    required this.y,
    required this.width,
    required this.height,
    required this.encoding,
  });

  final int x;
  final int y;
  final int width;
  final int height;
  final int encoding;
}

/// Pure RFB 3.8 protocol encoders, parsers, and RGBA8888 rect blitters.
class RfbProtocol {
  const RfbProtocol._();

  static const String clientVersion = 'RFB 003.008\n';
  static const int securityNone = 1;

  static const int msgSetPixelFormat = 0;
  static const int msgSetEncodings = 2;
  static const int msgFramebufferUpdateRequest = 3;

  static const int serverMsgFramebufferUpdate = 0;
  static const int serverMsgSetColourMapEntries = 1;
  static const int serverMsgBell = 2;
  static const int serverMsgServerCutText = 3;

  static const int encodingRaw = 0;
  static const int encodingCopyRect = 1;
  static const int encodingDesktopSize = -223;

  /// Encodes a 20-byte RFB `SetPixelFormat` message (big-endian wire fields).
  static Uint8List buildSetPixelFormat(RfbPixelFormat pf) {
    final bd = ByteData(20)
      ..setUint8(0, msgSetPixelFormat)
      ..setUint8(4, pf.bitsPerPixel)
      ..setUint8(5, pf.depth)
      ..setUint8(6, pf.bigEndian ? 1 : 0)
      ..setUint8(7, pf.trueColor ? 1 : 0)
      ..setUint16(8, pf.redMax, Endian.big)
      ..setUint16(10, pf.greenMax, Endian.big)
      ..setUint16(12, pf.blueMax, Endian.big)
      ..setUint8(14, pf.redShift)
      ..setUint8(15, pf.greenShift)
      ..setUint8(16, pf.blueShift);
    return bd.buffer.asUint8List();
  }

  /// Encodes an RFB `SetEncodings` message.
  static Uint8List buildSetEncodings(List<int> encodings) {
    final bd = ByteData(4 + (encodings.length * 4))
      ..setUint8(0, msgSetEncodings)
      ..setUint16(2, encodings.length, Endian.big);
    for (var i = 0; i < encodings.length; i++) {
      bd.setInt32(4 + (i * 4), encodings[i], Endian.big);
    }
    return bd.buffer.asUint8List();
  }

  /// Encodes a 10-byte RFB `FramebufferUpdateRequest` message.
  static Uint8List buildFramebufferUpdateRequest({
    required bool incremental,
    required int x,
    required int y,
    required int width,
    required int height,
  }) {
    final bd = ByteData(10)
      ..setUint8(0, msgFramebufferUpdateRequest)
      ..setUint8(1, incremental ? 1 : 0)
      ..setUint16(2, x, Endian.big)
      ..setUint16(4, y, Endian.big)
      ..setUint16(6, width, Endian.big)
      ..setUint16(8, height, Endian.big);
    return bd.buffer.asUint8List();
  }

  /// Parses the fixed 24-byte prefix of an RFB `ServerInit` message.
  static RfbServerInit parseServerInitPrefix(Uint8List bytes24) {
    if (bytes24.length < 24) {
      throw FormatException(
        'ServerInit prefix too short: got ${bytes24.length}, expected 24 bytes',
      );
    }
    final bd = ByteData.sublistView(bytes24);
    final width = bd.getUint16(0, Endian.big);
    final height = bd.getUint16(2, Endian.big);
    if (width <= 0 || height <= 0) {
      throw FormatException('Invalid RFB framebuffer size: ${width}x$height');
    }
    final pf = RfbPixelFormat(
      bitsPerPixel: bd.getUint8(4),
      depth: bd.getUint8(5),
      bigEndian: bd.getUint8(6) != 0,
      trueColor: bd.getUint8(7) != 0,
      redMax: bd.getUint16(8, Endian.big),
      greenMax: bd.getUint16(10, Endian.big),
      blueMax: bd.getUint16(12, Endian.big),
      redShift: bd.getUint8(14),
      greenShift: bd.getUint8(15),
      blueShift: bd.getUint8(16),
    );
    final nameLength = bd.getUint32(20, Endian.big);
    return RfbServerInit(
      width: width,
      height: height,
      pixelFormat: pf,
      nameLength: nameLength,
    );
  }

  /// Parses a 12-byte RFB rectangle header (encoding is signed big-endian i32).
  static RfbRectHeader parseRectHeader(Uint8List bytes12) {
    if (bytes12.length < 12) {
      throw FormatException(
        'RFB rect header too short: got ${bytes12.length}, expected 12 bytes',
      );
    }
    final bd = ByteData.sublistView(bytes12);
    return RfbRectHeader(
      x: bd.getUint16(0, Endian.big),
      y: bd.getUint16(2, Endian.big),
      width: bd.getUint16(4, Endian.big),
      height: bd.getUint16(6, Endian.big),
      encoding: bd.getInt32(8, Endian.big),
    );
  }

  /// Blits an RFB Raw rectangle directly into [rgbaBuffer] (`fbWidth*fbHeight*4`).
  ///
  /// Always forces alpha to `255` and returns `true` iff any output byte changed.
  static bool applyRawRect({
    required Uint8List rgbaBuffer,
    required int fbWidth,
    required int fbHeight,
    required int rx,
    required int ry,
    required int rw,
    required int rh,
    required Uint8List rawPixels,
    required RfbPixelFormat format,
  }) {
    if (rw <= 0 || rh <= 0) return false;
    final bpp = format.bitsPerPixel ~/ 8;
    if (bpp <= 0) {
      throw FormatException('Unsupported RFB bpp: ${format.bitsPerPixel}');
    }
    final requiredSrc = rw * rh * bpp;
    if (rawPixels.length < requiredSrc) {
      throw ArgumentError(
        'Raw rect payload too small: ${rawPixels.length} < $requiredSrc',
      );
    }

    final maxCols = math.min(rw, fbWidth - rx);
    final maxRows = math.min(rh, fbHeight - ry);
    final startCol = rx < 0 ? -rx : 0;
    final startRow = ry < 0 ? -ry : 0;
    if (startCol >= maxCols || startRow >= maxRows) return false;

    var changed = false;

    // Fast path 1: 32-bit RGBX little-endian ([R, G, B, X]) via Uint32List.
    if (format.bitsPerPixel == 32 &&
        !format.bigEndian &&
        format.trueColor &&
        format.redMax == 255 &&
        format.greenMax == 255 &&
        format.blueMax == 255 &&
        format.redShift == 0 &&
        format.greenShift == 8 &&
        format.blueShift == 16) {
      if ((rgbaBuffer.offsetInBytes & 3) == 0 &&
          (rawPixels.offsetInBytes & 3) == 0) {
        final dst32 = Uint32List.view(
          rgbaBuffer.buffer,
          rgbaBuffer.offsetInBytes,
          fbWidth * fbHeight,
        );
        final src32 = Uint32List.view(
          rawPixels.buffer,
          rawPixels.offsetInBytes,
          rw * rh,
        );
        for (var row = startRow; row < maxRows; row++) {
          var srcIdx = row * rw + startCol;
          var dstIdx = (ry + row) * fbWidth + (rx + startCol);
          for (var col = startCol; col < maxCols; col++) {
            final px = src32[srcIdx] | 0xFF000000;
            if (dst32[dstIdx] != px) {
              dst32[dstIdx] = px;
              changed = true;
            }
            srcIdx++;
            dstIdx++;
          }
        }
        return changed;
      }
      for (var row = startRow; row < maxRows; row++) {
        var srcIdx = (row * rw + startCol) * 4;
        var dstIdx = ((ry + row) * fbWidth + (rx + startCol)) * 4;
        for (var col = startCol; col < maxCols; col++) {
          final r = rawPixels[srcIdx];
          final g = rawPixels[srcIdx + 1];
          final b = rawPixels[srcIdx + 2];
          if (rgbaBuffer[dstIdx] != r ||
              rgbaBuffer[dstIdx + 1] != g ||
              rgbaBuffer[dstIdx + 2] != b ||
              rgbaBuffer[dstIdx + 3] != 255) {
            rgbaBuffer[dstIdx] = r;
            rgbaBuffer[dstIdx + 1] = g;
            rgbaBuffer[dstIdx + 2] = b;
            rgbaBuffer[dstIdx + 3] = 255;
            changed = true;
          }
          srcIdx += 4;
          dstIdx += 4;
        }
      }
      return changed;
    }

    // Fast path 2: 16-bit RGB565 little-endian via 65,536-entry Uint32List LUT.
    if (format.bitsPerPixel == 16 &&
        !format.bigEndian &&
        format.trueColor &&
        format.redMax == 31 &&
        format.greenMax == 63 &&
        format.blueMax == 31 &&
        format.redShift == 11 &&
        format.greenShift == 5 &&
        format.blueShift == 0) {
      final lut = AdbFramebufferProtocol.rgb565ToRgbaLut;
      if ((rgbaBuffer.offsetInBytes & 3) == 0) {
        final dst32 = Uint32List.view(
          rgbaBuffer.buffer,
          rgbaBuffer.offsetInBytes,
          fbWidth * fbHeight,
        );
        if ((rawPixels.offsetInBytes & 1) == 0) {
          final src16 = Uint16List.view(
            rawPixels.buffer,
            rawPixels.offsetInBytes,
            rw * rh,
          );
          for (var row = startRow; row < maxRows; row++) {
            var srcIdx = row * rw + startCol;
            var dstIdx = (ry + row) * fbWidth + (rx + startCol);
            for (var col = startCol; col < maxCols; col++) {
              final rgba = lut[src16[srcIdx]];
              if (dst32[dstIdx] != rgba) {
                dst32[dstIdx] = rgba;
                changed = true;
              }
              srcIdx++;
              dstIdx++;
            }
          }
        } else {
          for (var row = startRow; row < maxRows; row++) {
            var srcIdx = (row * rw + startCol) * 2;
            var dstIdx = (ry + row) * fbWidth + (rx + startCol);
            for (var col = startCol; col < maxCols; col++) {
              final rgba = lut[rawPixels[srcIdx] | (rawPixels[srcIdx + 1] << 8)];
              if (dst32[dstIdx] != rgba) {
                dst32[dstIdx] = rgba;
                changed = true;
              }
              srcIdx += 2;
              dstIdx++;
            }
          }
        }
        return changed;
      }
      for (var row = startRow; row < maxRows; row++) {
        var srcIdx = (row * rw + startCol) * 2;
        var dstIdx = ((ry + row) * fbWidth + (rx + startCol)) * 4;
        for (var col = startCol; col < maxCols; col++) {
          final rgba = lut[rawPixels[srcIdx] | (rawPixels[srcIdx + 1] << 8)];
          final r = rgba & 0xFF;
          final g = (rgba >> 8) & 0xFF;
          final b = (rgba >> 16) & 0xFF;
          if (rgbaBuffer[dstIdx] != r ||
              rgbaBuffer[dstIdx + 1] != g ||
              rgbaBuffer[dstIdx + 2] != b ||
              rgbaBuffer[dstIdx + 3] != 255) {
            rgbaBuffer[dstIdx] = r;
            rgbaBuffer[dstIdx + 1] = g;
            rgbaBuffer[dstIdx + 2] = b;
            rgbaBuffer[dstIdx + 3] = 255;
            changed = true;
          }
          srcIdx += 2;
          dstIdx += 4;
        }
      }
      return changed;
    }

    // Generic true-color fallback.
    final data = ByteData.sublistView(rawPixels);
    final endian = format.bigEndian ? Endian.big : Endian.little;
    for (var row = startRow; row < maxRows; row++) {
      var dstIdx = ((ry + row) * fbWidth + (rx + startCol)) * 4;
      for (var col = startCol; col < maxCols; col++) {
        final srcByte = (row * rw + col) * bpp;
        final px = bpp == 4
            ? data.getUint32(srcByte, endian)
            : bpp == 2
                ? data.getUint16(srcByte, endian)
                : rawPixels[srcByte];
        final r = _scaleChannel((px >> format.redShift) & format.redMax, format.redMax);
        final g = _scaleChannel((px >> format.greenShift) & format.greenMax, format.greenMax);
        final b = _scaleChannel((px >> format.blueShift) & format.blueMax, format.blueMax);
        if (rgbaBuffer[dstIdx] != r ||
            rgbaBuffer[dstIdx + 1] != g ||
            rgbaBuffer[dstIdx + 2] != b ||
            rgbaBuffer[dstIdx + 3] != 255) {
          rgbaBuffer[dstIdx] = r;
          rgbaBuffer[dstIdx + 1] = g;
          rgbaBuffer[dstIdx + 2] = b;
          rgbaBuffer[dstIdx + 3] = 255;
          changed = true;
        }
        dstIdx += 4;
      }
    }
    return changed;
  }

  /// Copies a rectangle inside [rgbaBuffer], safely handling overlap.
  ///
  /// Returns `true` iff any destination byte changed.
  static bool applyCopyRect({
    required Uint8List rgbaBuffer,
    required int fbWidth,
    required int fbHeight,
    required int dstX,
    required int dstY,
    required int width,
    required int height,
    required int srcX,
    required int srcY,
  }) {
    if (width <= 0 || height <= 0) return false;
    if (srcX == dstX && srcY == dstY) return false;

    final maxW = math.min(width, math.min(fbWidth - dstX, fbWidth - srcX));
    final maxH = math.min(height, math.min(fbHeight - dstY, fbHeight - srcY));
    if (maxW <= 0 || maxH <= 0 || dstX < 0 || dstY < 0 || srcX < 0 || srcY < 0) {
      return false;
    }

    final reverseRows = dstY > srcY;
    final reverseCols = dstY == srcY && dstX > srcX;
    var changed = false;

    if ((rgbaBuffer.offsetInBytes & 3) == 0) {
      final buf32 = Uint32List.view(
        rgbaBuffer.buffer,
        rgbaBuffer.offsetInBytes,
        fbWidth * fbHeight,
      );
      for (var rStep = 0; rStep < maxH; rStep++) {
        final row = reverseRows ? (maxH - 1 - rStep) : rStep;
        final sy = srcY + row;
        final dy = dstY + row;
        for (var cStep = 0; cStep < maxW; cStep++) {
          final col = reverseCols ? (maxW - 1 - cStep) : cStep;
          final srcIdx = sy * fbWidth + (srcX + col);
          final dstIdx = dy * fbWidth + (dstX + col);
          final px = buf32[srcIdx];
          if (buf32[dstIdx] != px) {
            buf32[dstIdx] = px;
            changed = true;
          }
        }
      }
      return changed;
    }

    for (var rStep = 0; rStep < maxH; rStep++) {
      final row = reverseRows ? (maxH - 1 - rStep) : rStep;
      final sy = srcY + row;
      final dy = dstY + row;
      for (var cStep = 0; cStep < maxW; cStep++) {
        final col = reverseCols ? (maxW - 1 - cStep) : cStep;
        final srcIdx = (sy * fbWidth + (srcX + col)) * 4;
        final dstIdx = (dy * fbWidth + (dstX + col)) * 4;
        final r = rgbaBuffer[srcIdx];
        final g = rgbaBuffer[srcIdx + 1];
        final b = rgbaBuffer[srcIdx + 2];
        final a = rgbaBuffer[srcIdx + 3];
        if (rgbaBuffer[dstIdx] != r ||
            rgbaBuffer[dstIdx + 1] != g ||
            rgbaBuffer[dstIdx + 2] != b ||
            rgbaBuffer[dstIdx + 3] != a) {
          rgbaBuffer[dstIdx] = r;
          rgbaBuffer[dstIdx + 1] = g;
          rgbaBuffer[dstIdx + 2] = b;
          rgbaBuffer[dstIdx + 3] = a;
          changed = true;
        }
      }
    }
    return changed;
  }

  static int _scaleChannel(int value, int maxValue) {
    if (maxValue <= 0) return 0;
    if (maxValue == 255) return value;
    return ((value * 255) + (maxValue ~/ 2)) ~/ maxValue;
  }
}

/// High-FPS host-side screen transport talking directly to QEMU1's built-in
/// RFB 3.8 VNC server (`127.0.0.1:5900`).
class VncScreenStreamClient extends ScreenStreamSource {
  VncScreenStreamClient({
    this.host = '127.0.0.1',
    this.port = 5900,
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

  Uint8List? _rgbaBuffer;
  Uint8List _rectScratchBuffer = Uint8List(0);
  int _fbWidth = 0;
  int _fbHeight = 0;

  final Queue<int> _frameTimestampsUs = Queue<int>();
  final Stopwatch _clock = Stopwatch();
  Timer? _fpsDecayTimer;
  String _lastReportedFps = '0.0';

  int _framesCaptured = 0;
  int _framesDecoded = 0;
  int _framesSkipped = 0;
  double _lastDecodeMs = 0;
  double _lastCaptureMs = 0;

  Socket? _activeSocket;
  bool _running = false;
  bool _disposed = false;
  bool _updateRequestInFlight = false;
  int _generation = 0;
  int _consecutiveFailures = 0;

  @override
  String get transportLabel => 'VNC';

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

  void _pruneOldTimestamps(int nowUs) {
    const windowUs = 1500000;
    while (_frameTimestampsUs.isNotEmpty &&
        nowUs - _frameTimestampsUs.first > windowUs) {
      _frameTimestampsUs.removeFirst();
    }
  }

  double _computeFps() {
    final nowUs = _clock.elapsedMicroseconds;
    _pruneOldTimestamps(nowUs);
    if (_frameTimestampsUs.length < 2) {
      return _frameTimestampsUs.length == 1 ? 1.0 : 0.0;
    }
    final elapsedUs = _frameTimestampsUs.last - _frameTimestampsUs.first;
    if (elapsedUs <= 0) return 0.0;
    return (_frameTimestampsUs.length - 1) * 1000000.0 / elapsedUs;
  }

  void _syncMetrics() {
    final fps = _computeFps();
    _lastReportedFps = fps.toStringAsFixed(1);
    _metrics = ScreenStreamMetrics(
      fps: fps,
      lastDecodeMs: _lastDecodeMs,
      lastCaptureMs: _lastCaptureMs,
      width: _fbWidth,
      height: _fbHeight,
      pixelFormat: 'RGBA8888',
      framesCaptured: _framesCaptured,
      framesDecoded: _framesDecoded,
      framesSkipped: _framesSkipped,
    );
  }

  void _startFpsDecayTimer() {
    _fpsDecayTimer?.cancel();
    _fpsDecayTimer = Timer.periodic(const Duration(milliseconds: 500), (_) {
      if (!_running || _disposed || _status != ScreenStreamStatus.streaming) {
        return;
      }
      final prevLabel = _lastReportedFps;
      final fps = _computeFps();
      final nextLabel = fps.toStringAsFixed(1);
      if (nextLabel != prevLabel) {
        _lastReportedFps = nextLabel;
        _metrics = ScreenStreamMetrics(
          fps: fps,
          lastDecodeMs: _lastDecodeMs,
          lastCaptureMs: _lastCaptureMs,
          width: _fbWidth,
          height: _fbHeight,
          pixelFormat: 'RGBA8888',
          framesCaptured: _framesCaptured,
          framesDecoded: _framesDecoded,
          framesSkipped: _framesSkipped,
        );
        _notify();
      }
    });
  }

  @override
  Future<void> start(String serial) async {
    if (_disposed) return;
    final gen = ++_generation;
    _running = true;
    _consecutiveFailures = 0;
    _frameTimestampsUs.clear();
    _framesCaptured = 0;
    _framesDecoded = 0;
    _framesSkipped = 0;
    _lastDecodeMs = 0;
    _lastCaptureMs = 0;
    _lastError = null;
    _lastReportedFps = '0.0';
    _clock
      ..reset()
      ..start();
    _status = ScreenStreamStatus.connecting;
    _syncMetrics();
    _startFpsDecayTimer();
    _notify();

    unawaited(_sessionLoop(gen));
  }

  @override
  Future<void> stop() async {
    _generation++;
    _running = false;
    _fpsDecayTimer?.cancel();
    _fpsDecayTimer = null;
    _clock.stop();
    _destroyActiveSocket();
    _disposeCurrentFrame();
    _frameTimestampsUs.clear();
    _framesCaptured = 0;
    _framesDecoded = 0;
    _framesSkipped = 0;
    _lastDecodeMs = 0;
    _lastCaptureMs = 0;
    _lastError = null;
    _lastReportedFps = '0.0';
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

  void _allocateFramebuffer(int width, int height) {
    _fbWidth = width;
    _fbHeight = height;
    final size = width * height * 4;
    _rgbaBuffer = Uint8List(size);
    _lastHeader = AdbFramebufferHeader(
      version: 0,
      bpp: 32,
      size: size,
      width: width,
      height: height,
      redOffset: 0,
      redLength: 8,
      greenOffset: 8,
      greenLength: 8,
      blueOffset: 16,
      blueLength: 8,
      alphaOffset: 24,
      alphaLength: 8,
    );
  }

  Future<void> _sessionLoop(int gen) async {
    while (_running && !_disposed && gen == _generation) {
      Socket? socket;
      SocketByteReader? reader;
      try {
        socket = await Socket.connect(host, port, timeout: connectTimeout);
        if (!_running || _disposed || gen != _generation) {
          socket.destroy();
          return;
        }
        socket.setOption(SocketOption.tcpNoDelay, true);
        _activeSocket = socket;
        reader = SocketByteReader(socket);

        // --- RFB 3.8 Handshake ---
        final serverVerBytes = await reader.readExact(12, readTimeout);
        final serverVer = ascii.decode(serverVerBytes, allowInvalid: true);
        if (!serverVer.startsWith('RFB ')) {
          throw FormatException('Invalid RFB banner: $serverVer');
        }
        socket.add(ascii.encode(RfbProtocol.clientVersion));
        await socket.flush();

        final nSecBytes = await reader.readExact(1, readTimeout);
        final numSec = nSecBytes[0];
        if (numSec == 0) {
          final reasonLenBytes = await reader.readExact(4, readTimeout);
          final reasonLen = ByteData.sublistView(reasonLenBytes).getUint32(0, Endian.big);
          final reasonBytes = reasonLen > 0
              ? await reader.readExact(reasonLen, readTimeout)
              : Uint8List(0);
          final reason = utf8.decode(reasonBytes, allowMalformed: true);
          throw StateError('VNC connection refused: $reason');
        }
        final secTypes = await reader.readExact(numSec, readTimeout);
        if (!secTypes.contains(RfbProtocol.securityNone)) {
          throw StateError('VNC server did not offer None security type');
        }
        socket.add(Uint8List.fromList(<int>[RfbProtocol.securityNone]));
        await socket.flush();

        final secResultBytes = await reader.readExact(4, readTimeout);
        final secResult = ByteData.sublistView(secResultBytes).getUint32(0, Endian.big);
        if (secResult != 0) {
          throw StateError('VNC SecurityResult failed: $secResult');
        }

        // ClientInit (shared = 1).
        socket.add(Uint8List.fromList(<int>[1]));
        await socket.flush();

        final initPrefix = await reader.readExact(24, readTimeout);
        final serverInit = RfbProtocol.parseServerInitPrefix(initPrefix);
        if (serverInit.nameLength > 0) {
          await reader.readExact(serverInit.nameLength, readTimeout);
        }

        // Negotiate native 16-bit RGB565 (cuts QEMU1 software conversion + TCP
        // bytes by >50% vs RGBX32; unpacked host-side via 65,536-entry LUT).
        const wireFormat = RfbPixelFormat.rgb565Le;
        final wireBpp = wireFormat.bitsPerPixel ~/ 8;
        _allocateFramebuffer(serverInit.width, serverInit.height);
        socket.add(RfbProtocol.buildSetPixelFormat(wireFormat));
        socket.add(
          RfbProtocol.buildSetEncodings(const <int>[
            RfbProtocol.encodingCopyRect,
            RfbProtocol.encodingRaw,
            RfbProtocol.encodingDesktopSize,
          ]),
        );
        _updateRequestInFlight = false;
        _sendUpdateRequest(socket, incremental: false);
        await socket.flush();

        _consecutiveFailures = 0;

        // --- Persistent incremental update loop ---
        while (_running && !_disposed && gen == _generation) {
          // Wait with no timeout on idle message type byte (0 bytes/s idle).
          final msgTypeBytes = await reader.readExact(1);
          final msgType = msgTypeBytes[0];

          if (msgType == RfbProtocol.serverMsgFramebufferUpdate) {
            _updateRequestInFlight = false;
            final captureStopwatch = Stopwatch()..start();
            final fbuHeader = await reader.readExact(3, readTimeout);
            final numRects = ByteData.sublistView(fbuHeader).getUint16(1, Endian.big);

            var anyChanged = false;
            var needFullRefresh = false;

            for (var i = 0; i < numRects; i++) {
              final rectBytes = await reader.readExact(12, readTimeout);
              final rect = RfbProtocol.parseRectHeader(rectBytes);

              if (rect.encoding == RfbProtocol.encodingDesktopSize) {
                if (rect.width > 0 && rect.height > 0) {
                  _allocateFramebuffer(rect.width, rect.height);
                  needFullRefresh = true;
                }
                continue;
              }

              if (rect.encoding == RfbProtocol.encodingRaw) {
                final byteCount = rect.width * rect.height * wireBpp;
                if (_rectScratchBuffer.length < byteCount) {
                  _rectScratchBuffer = Uint8List(byteCount);
                }
                await reader.readExactInto(
                  _rectScratchBuffer,
                  byteCount,
                  readTimeout,
                );
                if (RfbProtocol.applyRawRect(
                  rgbaBuffer: _rgbaBuffer!,
                  fbWidth: _fbWidth,
                  fbHeight: _fbHeight,
                  rx: rect.x,
                  ry: rect.y,
                  rw: rect.width,
                  rh: rect.height,
                  rawPixels: _rectScratchBuffer,
                  format: wireFormat,
                )) {
                  anyChanged = true;
                }
              } else if (rect.encoding == RfbProtocol.encodingCopyRect) {
                final srcPos = await reader.readExact(4, readTimeout);
                final srcBd = ByteData.sublistView(srcPos);
                final srcX = srcBd.getUint16(0, Endian.big);
                final srcY = srcBd.getUint16(2, Endian.big);
                if (RfbProtocol.applyCopyRect(
                  rgbaBuffer: _rgbaBuffer!,
                  fbWidth: _fbWidth,
                  fbHeight: _fbHeight,
                  dstX: rect.x,
                  dstY: rect.y,
                  width: rect.width,
                  height: rect.height,
                  srcX: srcX,
                  srcY: srcY,
                )) {
                  anyChanged = true;
                }
              } else {
                throw FormatException(
                  'Unsupported RFB encoding: ${rect.encoding}',
                );
              }
            }

            captureStopwatch.stop();
            _lastCaptureMs = captureStopwatch.elapsedMicroseconds / 1000.0;

            // Pipeline next request BEFORE decoding so QEMU1 prepares next frame in parallel.
            if (!_running || _disposed || gen != _generation) {
              break;
            }
            _sendUpdateRequest(socket, incremental: !needFullRefresh);
            await socket.flush();

            _framesCaptured++;
            if (!anyChanged && _currentFrame != null) {
              _framesSkipped++;
              continue;
            }

            final decodeStopwatch = Stopwatch()..start();
            final newImage = await _pixelDecoder(
              _rgbaBuffer!,
              _fbWidth,
              _fbHeight,
            );
            decodeStopwatch.stop();

            if (!_running || _disposed || gen != _generation) {
              newImage.dispose();
              return;
            }

            final oldImage = _currentFrame;
            _currentFrame = newImage;
            publishFrame(newImage);
            oldImage?.dispose();

            _lastDecodeMs = decodeStopwatch.elapsedMicroseconds / 1000.0;
            _framesDecoded++;
            _frameTimestampsUs.addLast(_clock.elapsedMicroseconds);
            _lastError = null;
            _status = ScreenStreamStatus.streaming;
            _syncMetrics();
            _notify();
          } else if (msgType == RfbProtocol.serverMsgSetColourMapEntries) {
            final hdr = await reader.readExact(5, readTimeout);
            final numColors = ByteData.sublistView(hdr).getUint16(3, Endian.big);
            if (numColors > 0) {
              await reader.readExact(numColors * 6, readTimeout);
            }
          } else if (msgType == RfbProtocol.serverMsgBell) {
            // No payload.
          } else if (msgType == RfbProtocol.serverMsgServerCutText) {
            final hdr = await reader.readExact(7, readTimeout);
            final textLen = ByteData.sublistView(hdr).getUint32(3, Endian.big);
            if (textLen > 0) {
              await reader.readExact(textLen, readTimeout);
            }
          } else {
            throw FormatException('Unknown RFB server message type: $msgType');
          }
        }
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
        _updateRequestInFlight = false;
        _lastError = error.toString();
        _status = _consecutiveFailures >= 5
            ? ScreenStreamStatus.error
            : ScreenStreamStatus.reconnecting;
        _syncMetrics();
        _notify();

        final backoffMs = math.min(300 * _consecutiveFailures, 1500);
        await Future<void>.delayed(Duration(milliseconds: backoffMs));
      } finally {
        await reader?.close();
        if (socket != null) {
          if (identical(_activeSocket, socket)) {
            _activeSocket = null;
          }
          socket.destroy();
        }
      }
    }
  }

  void _sendUpdateRequest(Socket socket, {required bool incremental}) {
    if (_updateRequestInFlight) return;
    _updateRequestInFlight = true;
    socket.add(
      RfbProtocol.buildFramebufferUpdateRequest(
        incremental: incremental,
        x: 0,
        y: 0,
        width: _fbWidth,
        height: _fbHeight,
      ),
    );
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    _running = false;
    _fpsDecayTimer?.cancel();
    _fpsDecayTimer = null;
    _clock.stop();
    _destroyActiveSocket();
    _disposeCurrentFrame();
    super.dispose();
  }
}
