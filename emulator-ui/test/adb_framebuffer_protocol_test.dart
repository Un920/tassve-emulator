import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:tassve_workbench/services/screen_stream_service.dart';

Uint8List _buildV1HeaderBytes({
  required int bpp,
  required int size,
  required int width,
  required int height,
  required int rOff,
  required int rLen,
  required int bOff,
  required int bLen,
  required int gOff,
  required int gLen,
  required int aOff,
  required int aLen,
}) {
  final bd = ByteData(52);
  final values = <int>[
    1, bpp, size, width, height,
    rOff, rLen, bOff, bLen, gOff, gLen, aOff, aLen,
  ];
  for (var i = 0; i < values.length; i++) {
    bd.setUint32(i * 4, values[i], Endian.little);
  }
  return bd.buffer.asUint8List();
}

void main() {
  group('AdbFramebufferProtocol', () {
    test('formats 4-hex-digit length-prefixed ADB requests', () {
      expect(
        ascii.decode(AdbFramebufferProtocol.formatRequest('host:transport:127.0.0.1:5555')),
        '001dhost:transport:127.0.0.1:5555',
      );
      expect(
        ascii.decode(AdbFramebufferProtocol.formatRequest('framebuffer:')),
        '000cframebuffer:',
      );
    });

    test('parses v1 RGB565, v2 RGBA8888, and v16 legacy headers', () {
      final v1 = AdbFramebufferProtocol.parseHeader(
        _buildV1HeaderBytes(
          bpp: 16,
          size: 153600,
          width: 240,
          height: 320,
          rOff: 11,
          rLen: 5,
          bOff: 0,
          bLen: 5,
          gOff: 5,
          gLen: 6,
          aOff: 0,
          aLen: 0,
        ),
      );
      expect(v1.version, 1);
      expect(v1.width, 240);
      expect(v1.height, 320);
      expect(v1.size, 153600);
      expect(v1.pixelFormatLabel, 'RGB565');

      final v2Bd = ByteData(56);
      final v2Vals = <int>[2, 32, 0, 16, 2, 2, 0, 8, 16, 8, 8, 8, 24, 8];
      for (var i = 0; i < v2Vals.length; i++) {
        v2Bd.setUint32(i * 4, v2Vals[i], Endian.little);
      }
      final v2 = AdbFramebufferProtocol.parseHeader(v2Bd.buffer.asUint8List());
      expect(v2.version, 2);
      expect(v2.bpp, 32);
      expect(v2.pixelFormatLabel, 'RGBA8888');

      final v16Bd = ByteData(16)
        ..setUint32(0, 16, Endian.little)
        ..setUint32(4, 153600, Endian.little)
        ..setUint32(8, 240, Endian.little)
        ..setUint32(12, 320, Endian.little);
      final v16 = AdbFramebufferProtocol.parseHeader(v16Bd.buffer.asUint8List());
      expect(v16.version, 16);
      expect(v16.pixelFormatLabel, 'RGB565');

      final badBd = ByteData(4)..setUint32(0, 99, Endian.little);
      expect(
        () => AdbFramebufferProtocol.parseHeader(badBd.buffer.asUint8List()),
        throwsFormatException,
      );
    });

    test('unpacks RGB565 accurately into a reusable RGBA8888 buffer', () {
      const header = AdbFramebufferHeader(
        version: 1,
        bpp: 16,
        size: 8,
        width: 2,
        height: 2,
        redOffset: 11,
        redLength: 5,
        greenOffset: 5,
        greenLength: 6,
        blueOffset: 0,
        blueLength: 5,
        alphaOffset: 0,
        alphaLength: 0,
      );
      // Pixels: pure red (0xF800), pure green (0x07E0), pure blue (0x001F), white (0xFFFF)
      final srcBd = ByteData(8)
        ..setUint16(0, 0xF800, Endian.little)
        ..setUint16(2, 0x07E0, Endian.little)
        ..setUint16(4, 0x001F, Endian.little)
        ..setUint16(6, 0xFFFF, Endian.little);
      final dst = Uint8List(16);

      AdbFramebufferProtocol.unpackToRgba8888(
        header: header,
        source: srcBd.buffer.asUint8List(),
        destination: dst,
      );

      expect(dst.sublist(0, 4), <int>[255, 0, 0, 255]);
      expect(dst.sublist(4, 8), <int>[0, 255, 0, 255]);
      expect(dst.sublist(8, 12), <int>[0, 0, 255, 255]);
      expect(dst.sublist(12, 16), <int>[255, 255, 255, 255]);
    });

    test('unpacks 32-bit RGBA8888 and BGRA8888 (forcing alpha 255 when absent)', () {
      const rgbaNoAlpha = AdbFramebufferHeader(
        version: 1,
        bpp: 32,
        size: 4,
        width: 1,
        height: 1,
        redOffset: 0,
        redLength: 8,
        greenOffset: 8,
        greenLength: 8,
        blueOffset: 16,
        blueLength: 8,
        alphaOffset: 0,
        alphaLength: 0,
      );
      final dst = Uint8List(4);
      AdbFramebufferProtocol.unpackToRgba8888(
        header: rgbaNoAlpha,
        source: Uint8List.fromList(<int>[12, 34, 56, 0]),
        destination: dst,
      );
      expect(dst, <int>[12, 34, 56, 255]);

      const bgraHeader = AdbFramebufferHeader(
        version: 2,
        bpp: 32,
        size: 4,
        width: 1,
        height: 1,
        redOffset: 16,
        redLength: 8,
        greenOffset: 8,
        greenLength: 8,
        blueOffset: 0,
        blueLength: 8,
        alphaOffset: 24,
        alphaLength: 8,
      );
      AdbFramebufferProtocol.unpackToRgba8888(
        header: bgraHeader,
        source: Uint8List.fromList(<int>[56, 34, 12, 200]),
        destination: dst,
      );
      expect(dst, <int>[12, 34, 56, 200]);
    });

    test('bytesEqual detects identical buffers and single-byte changes', () {
      final a = Uint8List.fromList(List<int>.generate(19, (i) => i));
      final b = Uint8List.fromList(List<int>.generate(19, (i) => i));
      expect(AdbFramebufferProtocol.bytesEqual(a, b), isTrue);

      b[0] = 99;
      expect(AdbFramebufferProtocol.bytesEqual(a, b), isFalse);
      b[0] = 0;

      b[18] = 99;
      expect(AdbFramebufferProtocol.bytesEqual(a, b), isFalse);
    });
  });

  group('AdbFramebufferClient loopback', () {
    test('deduplicates idle frames, disposes replaced images, and recovers from drop', () async {
      final hdr = _buildV1HeaderBytes(
        bpp: 16,
        size: 8,
        width: 2,
        height: 2,
        rOff: 11,
        rLen: 5,
        bOff: 0,
        bLen: 5,
        gOff: 5,
        gLen: 6,
        aOff: 0,
        aLen: 0,
      );
      final frameA = Uint8List.fromList(<int>[0x00, 0xF8, 0x00, 0xF8, 0x00, 0xF8, 0x00, 0xF8]);
      final frameB = Uint8List.fromList(<int>[0x1F, 0x00, 0x1F, 0x00, 0x1F, 0x00, 0x1F, 0x00]);
      final responses = <Uint8List?>[frameA, frameA, null, frameB];
      var callIndex = 0;

      final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);

      final serverSub = server.listen((socket) {
        final buf = <int>[];
        var stage = 0;
        socket.listen((chunk) {
          buf.addAll(chunk);
          while (buf.length >= 4) {
            final len = int.parse(ascii.decode(buf.sublist(0, 4)), radix: 16);
            if (buf.length < 4 + len) break;
            final cmd = ascii.decode(buf.sublist(4, 4 + len));
            buf.removeRange(0, 4 + len);
            if (stage == 0 && cmd == 'host:transport:127.0.0.1:5555') {
              stage = 1;
              socket.add(ascii.encode('OKAY'));
            } else if (stage == 1 && cmd == 'framebuffer:') {
              final payload = callIndex < responses.length
                  ? responses[callIndex]
                  : frameB;
              callIndex++;
              if (payload == null) {
                socket.destroy();
                return;
              }
              socket.add(ascii.encode('OKAY'));
              socket.add(hdr);
              socket.add(payload);
              unawaited(socket.flush().then((_) => socket.close()));
            }
          }
        });
      });
      addTearDown(serverSub.cancel);

      final decodedImages = <ui.Image>[];
      final client = AdbFramebufferClient(
        host: InternetAddress.loopbackIPv4.address,
        port: server.port,
        pixelDecoder: (bytes, width, height) async {
          final c = Completer<ui.Image>();
          ui.decodeImageFromPixels(
            bytes,
            width,
            height,
            ui.PixelFormat.rgba8888,
            (img) {
              decodedImages.add(img);
              c.complete(img);
            },
          );
          return c.future;
        },
      );
      addTearDown(client.dispose);

      final sawTwoDecoded = Completer<void>();
      var sawReconnecting = false;
      client.addListener(() {
        if (client.status == ScreenStreamStatus.reconnecting) {
          sawReconnecting = true;
        }
        if (client.metrics.framesDecoded >= 2 && !sawTwoDecoded.isCompleted) {
          sawTwoDecoded.complete();
        }
      });

      await client.start('127.0.0.1:5555');
      await sawTwoDecoded.future.timeout(const Duration(seconds: 5));

      expect(client.status, ScreenStreamStatus.streaming);
      expect(sawReconnecting, isTrue);
      expect(client.metrics.framesSkipped, greaterThanOrEqualTo(1));
      expect(decodedImages.length, 2);
      expect(decodedImages[0].debugDisposed, isTrue);
      expect(decodedImages[1].debugDisposed, isFalse);

      await client.stop();
      expect(client.status, ScreenStreamStatus.idle);
      expect(client.currentFrame, isNull);
      expect(decodedImages[1].debugDisposed, isTrue);
    });
  });
}
