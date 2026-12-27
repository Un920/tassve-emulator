import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:tassve_workbench/services/screen_stream_service.dart';
import 'package:tassve_workbench/services/vnc_screen_stream_client.dart';

Uint8List _rectHeader(int x, int y, int w, int h, int enc) {
  final bd = ByteData(12)
    ..setUint16(0, x, Endian.big)
    ..setUint16(2, y, Endian.big)
    ..setUint16(4, w, Endian.big)
    ..setUint16(6, h, Endian.big)
    ..setInt32(8, enc, Endian.big);
  return bd.buffer.asUint8List();
}

Uint8List _fbuHeader(int nRects) {
  final bd = ByteData(4)
    ..setUint8(0, RfbProtocol.serverMsgFramebufferUpdate)
    ..setUint8(1, 0)
    ..setUint16(2, nRects, Endian.big);
  return bd.buffer.asUint8List();
}

void main() {
  group('RfbProtocol', () {
    test('encodes SetPixelFormat, SetEncodings, and FramebufferUpdateRequest in BE', () {
      final pf = RfbProtocol.buildSetPixelFormat(RfbPixelFormat.rgbx32Le);
      expect(pf.length, 20);
      expect(pf[0], 0);
      expect(pf[4], 32); // bpp
      expect(pf[5], 24); // depth
      expect(pf[6], 0); // little-endian pixels
      expect(pf[7], 1); // trueColor
      final pfBd = ByteData.sublistView(pf);
      expect(pfBd.getUint16(8, Endian.big), 255);
      expect(pfBd.getUint16(10, Endian.big), 255);
      expect(pfBd.getUint16(12, Endian.big), 255);
      expect(pf[14], 0);
      expect(pf[15], 8);
      expect(pf[16], 16);

      final enc = RfbProtocol.buildSetEncodings(<int>[
        RfbProtocol.encodingCopyRect,
        RfbProtocol.encodingRaw,
        RfbProtocol.encodingDesktopSize,
      ]);
      expect(enc.length, 16);
      final encBd = ByteData.sublistView(enc);
      expect(encBd.getUint8(0), 2);
      expect(encBd.getUint16(2, Endian.big), 3);
      expect(encBd.getInt32(4, Endian.big), 1);
      expect(encBd.getInt32(8, Endian.big), 0);
      expect(encBd.getInt32(12, Endian.big), -223);

      final req = RfbProtocol.buildFramebufferUpdateRequest(
        incremental: true,
        x: 1,
        y: 2,
        width: 240,
        height: 320,
      );
      expect(req.length, 10);
      final reqBd = ByteData.sublistView(req);
      expect(reqBd.getUint8(0), 3);
      expect(reqBd.getUint8(1), 1);
      expect(reqBd.getUint16(2, Endian.big), 1);
      expect(reqBd.getUint16(4, Endian.big), 2);
      expect(reqBd.getUint16(6, Endian.big), 240);
      expect(reqBd.getUint16(8, Endian.big), 320);
    });

    test('parses ServerInit prefix and signed rect headers', () {
      final bd = ByteData(24)
        ..setUint16(0, 240, Endian.big)
        ..setUint16(2, 320, Endian.big)
        ..setUint8(4, 16)
        ..setUint8(5, 16)
        ..setUint8(6, 0)
        ..setUint8(7, 1)
        ..setUint16(8, 31, Endian.big)
        ..setUint16(10, 63, Endian.big)
        ..setUint16(12, 31, Endian.big)
        ..setUint8(14, 11)
        ..setUint8(15, 5)
        ..setUint8(16, 0)
        ..setUint32(20, 4, Endian.big);
      final init = RfbProtocol.parseServerInitPrefix(bd.buffer.asUint8List());
      expect(init.width, 240);
      expect(init.height, 320);
      expect(init.pixelFormat.bitsPerPixel, 16);
      expect(init.pixelFormat.redMax, 31);
      expect(init.nameLength, 4);

      final rect = RfbProtocol.parseRectHeader(
        _rectHeader(0, 0, 240, 320, RfbProtocol.encodingDesktopSize),
      );
      expect(rect.width, 240);
      expect(rect.height, 320);
      expect(rect.encoding, -223);
    });

    test('applyRawRect handles RGBX32 LE (alpha forced 255), dirty rect, and dedup', () {
      final fb = Uint8List(4 * 4 * 4);
      final red2x2 = Uint8List.fromList(<int>[
        200, 10, 20, 0, 200, 10, 20, 0,
        200, 10, 20, 0, 200, 10, 20, 0,
      ]);

      final changed1 = RfbProtocol.applyRawRect(
        rgbaBuffer: fb,
        fbWidth: 4,
        fbHeight: 4,
        rx: 1,
        ry: 1,
        rw: 2,
        rh: 2,
        rawPixels: red2x2,
        format: RfbPixelFormat.rgbx32Le,
      );
      expect(changed1, isTrue);
      // Outside dirty rect remains zero
      expect(fb.sublist(0, 4), <int>[0, 0, 0, 0]);
      // Inside dirty rect at (1,1) has alpha forced to 255
      expect(fb.sublist((1 * 4 + 1) * 4, (1 * 4 + 1) * 4 + 4), <int>[200, 10, 20, 255]);

      final changed2 = RfbProtocol.applyRawRect(
        rgbaBuffer: fb,
        fbWidth: 4,
        fbHeight: 4,
        rx: 1,
        ry: 1,
        rw: 2,
        rh: 2,
        rawPixels: red2x2,
        format: RfbPixelFormat.rgbx32Le,
      );
      expect(changed2, isFalse);
    });

    test('rgb565ToRgbaLut maps primary colors and opaque alpha accurately', () {
      final lut = AdbFramebufferProtocol.rgb565ToRgbaLut;
      expect(lut.length, 65536);
      expect(lut[0x0000], 0xFF000000); // black, alpha 255
      expect(lut[0xF800], 0xFF0000FF); // red in LE RGBA u32
      expect(lut[0x07E0], 0xFF00FF00); // green
      expect(lut[0x001F], 0xFFFF0000); // blue
      expect(lut[0xFFFF], 0xFFFFFFFF); // white
    });

    test('applyRawRect unpacks 16-bit RGB565 LE accurately (aligned + dedup + unaligned)', () {
      final fb = Uint8List(2 * 2 * 4);
      final bd = ByteData(8)
        ..setUint16(0, 0xF800, Endian.little)
        ..setUint16(2, 0x07E0, Endian.little)
        ..setUint16(4, 0x001F, Endian.little)
        ..setUint16(6, 0xFFFF, Endian.little);
      final changed = RfbProtocol.applyRawRect(
        rgbaBuffer: fb,
        fbWidth: 2,
        fbHeight: 2,
        rx: 0,
        ry: 0,
        rw: 2,
        rh: 2,
        rawPixels: bd.buffer.asUint8List(),
        format: RfbPixelFormat.rgb565Le,
      );
      expect(changed, isTrue);
      expect(fb.sublist(0, 4), <int>[255, 0, 0, 255]);
      expect(fb.sublist(4, 8), <int>[0, 255, 0, 255]);
      expect(fb.sublist(8, 12), <int>[0, 0, 255, 255]);
      expect(fb.sublist(12, 16), <int>[255, 255, 255, 255]);

      // Dedup returns false when identical RGB565 rect arrives.
      final changedAgain = RfbProtocol.applyRawRect(
        rgbaBuffer: fb,
        fbWidth: 2,
        fbHeight: 2,
        rx: 0,
        ry: 0,
        rw: 2,
        rh: 2,
        rawPixels: bd.buffer.asUint8List(),
        format: RfbPixelFormat.rgb565Le,
      );
      expect(changedAgain, isFalse);

      // Unaligned source view (offset 1) still decodes identically.
      final padded = Uint8List(9);
      padded.setRange(1, 9, bd.buffer.asUint8List());
      final unalignedSrc = Uint8List.sublistView(padded, 1, 9);
      final fb2 = Uint8List(2 * 2 * 4);
      expect(
        RfbProtocol.applyRawRect(
          rgbaBuffer: fb2,
          fbWidth: 2,
          fbHeight: 2,
          rx: 0,
          ry: 0,
          rw: 2,
          rh: 2,
          rawPixels: unalignedSrc,
          format: RfbPixelFormat.rgb565Le,
        ),
        isTrue,
      );
      expect(fb2, equals(fb));
    });

    test('applyCopyRect handles overlapping vertical and horizontal shifts', () {
      final fb = Uint8List(4 * 4 * 4);
      for (var y = 0; y < 4; y++) {
        for (var x = 0; x < 4; x++) {
          final i = (y * 4 + x) * 4;
          fb[i] = x;
          fb[i + 1] = y;
          fb[i + 2] = 0;
          fb[i + 3] = 255;
        }
      }

      // Copy rows 0..1 to rows 1..2 (overlapping downward shift)
      final changedDown = RfbProtocol.applyCopyRect(
        rgbaBuffer: fb,
        fbWidth: 4,
        fbHeight: 4,
        dstX: 0,
        dstY: 1,
        width: 4,
        height: 2,
        srcX: 0,
        srcY: 0,
      );
      expect(changedDown, isTrue);
      expect(fb[(1 * 4 + 2) * 4 + 1], 0); // row 1 came from row 0
      expect(fb[(2 * 4 + 2) * 4 + 1], 1); // row 2 came from row 1

      // Copy cols 0..1 to cols 1..2 on row 3 (overlapping rightward shift)
      final changedRight = RfbProtocol.applyCopyRect(
        rgbaBuffer: fb,
        fbWidth: 4,
        fbHeight: 4,
        dstX: 1,
        dstY: 3,
        width: 2,
        height: 1,
        srcX: 0,
        srcY: 3,
      );
      expect(changedRight, isTrue);
      expect(fb[(3 * 4 + 1) * 4], 0); // col 1 came from col 0
      expect(fb[(3 * 4 + 2) * 4], 1); // col 2 came from col 1
    });
  });

  group('VncScreenStreamClient loopback', () {
    test('performs RFB 3.8 handshake, skips duplicate rect, applies dirty rect + CopyRect, disposes images, and reconnects', () async {
      final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);

      var connCount = 0;
      var clientBpp = 0;
      final serverSub = server.listen((socket) {
        connCount++;
        final connId = connCount;
        socket.add(ascii.encode('RFB 003.008\n'));

        final buf = <int>[];
        var stage = 0; // 0=ver, 1=sec, 2=clientInit, 3=streaming
        var fbuCount = 0;

        socket.listen((chunk) {
          buf.addAll(chunk);
          while (true) {
            if (stage == 0) {
              if (buf.length < 12) break;
              buf.removeRange(0, 12);
              stage = 1;
              socket.add(Uint8List.fromList(<int>[1, 1])); // 1 security type: None
            } else if (stage == 1) {
              if (buf.isEmpty) break;
              buf.removeRange(0, 1);
              stage = 2;
              socket.add(Uint8List(4)); // SecurityResult OK
            } else if (stage == 2) {
              if (buf.isEmpty) break;
              buf.removeRange(0, 1);
              stage = 3;
              final si = ByteData(24)
                ..setUint16(0, 2, Endian.big)
                ..setUint16(2, 2, Endian.big)
                ..setUint8(4, 16)
                ..setUint8(5, 16)
                ..setUint8(6, 0)
                ..setUint8(7, 1)
                ..setUint16(8, 31, Endian.big)
                ..setUint16(10, 63, Endian.big)
                ..setUint16(12, 31, Endian.big)
                ..setUint8(14, 11)
                ..setUint8(15, 5)
                ..setUint8(16, 0)
                ..setUint32(20, 4, Endian.big);
              socket.add(si.buffer.asUint8List());
              socket.add(ascii.encode('QEMU'));
            } else {
              if (buf.isEmpty) break;
              final msgType = buf[0];
              if (msgType == 0) {
                if (buf.length < 20) break;
                clientBpp = buf[4];
                buf.removeRange(0, 20);
              } else if (msgType == 2) {
                if (buf.length < 4) break;
                final n = ByteData.sublistView(Uint8List.fromList(buf.sublist(0, 4)))
                    .getUint16(2, Endian.big);
                if (buf.length < 4 + n * 4) break;
                buf.removeRange(0, 4 + n * 4);
              } else if (msgType == 3) {
                if (buf.length < 10) break;
                buf.removeRange(0, 10);
                fbuCount++;

                if (connId == 1) {
                  if (fbuCount == 1) {
                    // Initial full 2x2 red frame in RGB565 LE (0xF800)
                    socket.add(_fbuHeader(1));
                    socket.add(_rectHeader(0, 0, 2, 2, 0));
                    socket.add(Uint8List.fromList(<int>[
                      0x00, 0xF8, 0x00, 0xF8,
                      0x00, 0xF8, 0x00, 0xF8,
                    ]));
                  } else if (fbuCount == 2) {
                    // Identical 1x1 red rect -> must be skipped
                    socket.add(_fbuHeader(1));
                    socket.add(_rectHeader(0, 0, 1, 1, 0));
                    socket.add(Uint8List.fromList(<int>[0x00, 0xF8]));
                  } else if (fbuCount == 3) {
                    // Drop socket to verify auto-reconnect
                    socket.destroy();
                    return;
                  }
                } else {
                  if (fbuCount == 1) {
                    // Changed frame: Raw 1x1 green (0x07E0) at (0,0) + CopyRect (0,0)->(1,1)
                    socket.add(_fbuHeader(2));
                    socket.add(_rectHeader(0, 0, 1, 1, 0));
                    socket.add(Uint8List.fromList(<int>[0xE0, 0x07]));
                    socket.add(_rectHeader(1, 1, 1, 1, 1));
                    socket.add(Uint8List.fromList(<int>[0, 0, 0, 0]));
                  }
                }
              } else {
                break;
              }
            }
          }
        });
      });
      addTearDown(serverSub.cancel);

      final decoded = <ui.Image>[];
      final client = VncScreenStreamClient(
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
              decoded.add(img);
              c.complete(img);
            },
          );
          return c.future;
        },
      );
      addTearDown(client.dispose);

      var sawReconnecting = false;
      var hasFrameTransitions = 0;
      var frameNotifierUpdates = 0;
      client.hasFrameListenable.addListener(() => hasFrameTransitions++);
      client.frameListenable.addListener(() => frameNotifierUpdates++);
      final sawSecond = Completer<void>();
      client.addListener(() {
        if (client.status == ScreenStreamStatus.reconnecting) {
          sawReconnecting = true;
        }
        if (client.metrics.framesDecoded >= 2 && !sawSecond.isCompleted) {
          sawSecond.complete();
        }
      });

      await client.start('127.0.0.1:5555');
      await sawSecond.future.timeout(const Duration(seconds: 5));

      expect(client.transportLabel, 'VNC');
      expect(client.status, ScreenStreamStatus.streaming);
      expect(clientBpp, 16);
      expect(sawReconnecting, isTrue);
      expect(client.metrics.framesSkipped, greaterThanOrEqualTo(1));
      expect(decoded.length, 2);
      expect(frameNotifierUpdates, greaterThanOrEqualTo(2));
      expect(hasFrameTransitions, 1);
      expect(client.hasFrameListenable.value, isTrue);
      expect(client.statusSummaryListenable.value, startsWith('VNC • '));
      expect(decoded[0].debugDisposed, isTrue);
      expect(decoded[1].debugDisposed, isFalse);

      await client.stop();
      expect(client.status, ScreenStreamStatus.idle);
      expect(client.currentFrame, isNull);
      expect(client.hasFrameListenable.value, isFalse);
      expect(decoded[1].debugDisposed, isTrue);
    });
  });
}
