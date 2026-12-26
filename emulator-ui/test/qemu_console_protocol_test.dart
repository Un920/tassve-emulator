import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tassve_workbench/services/qemu_console_client.dart';

void main() {
  group('QemuConsoleProtocol', () {
    test('formats all 6 verified GT-S5570I hardware keys with EV_SYN:0:0', () {
      const expected = <HardwareButton, String>{
        HardwareButton.power: 'KEY_POWER',
        HardwareButton.volumeUp: 'KEY_VOLUMEUP',
        HardwareButton.volumeDown: 'KEY_VOLUMEDOWN',
        HardwareButton.menu: 'KEY_MENU',
        HardwareButton.home: 'KEY_HOME',
        HardwareButton.back: 'KEY_BACK',
      };

      for (final entry in expected.entries) {
        expect(entry.key.evKeyName, entry.value);
        expect(
          QemuConsoleProtocol.formatKeyEvent(entry.key, pressed: true),
          'event send EV_KEY:${entry.value}:1 EV_SYN:0:0',
        );
        expect(
          QemuConsoleProtocol.formatKeyEvent(entry.key, pressed: false),
          'event send EV_KEY:${entry.value}:0 EV_SYN:0:0',
        );
      }
    });

    test('parses OK, multi-line output, and KO error responses', () {
      final ok = QemuConsoleProtocol.parseResponse('OK\r\n');
      expect(ok.ok, isTrue);
      expect(ok.lines, isEmpty);
      expect(ok.errorMessage, isNull);

      final multi = QemuConsoleProtocol.parseResponse(
        'virtual device is running\r\nOK\r\n',
      );
      expect(multi.ok, isTrue);
      expect(multi.body, 'virtual device is running');

      final ko = QemuConsoleProtocol.parseResponse(
        'KO: unknown command, try help\r\n',
      );
      expect(ko.ok, isFalse);
      expect(ko.errorMessage, 'unknown command, try help');
    });

    test('detects auth-required console banner', () {
      expect(
        QemuConsoleProtocol.requiresAuth(
          'Android Console: Authentication required\r\n',
        ),
        isTrue,
      );
      expect(QemuConsoleProtocol.requiresAuth('OK\r\n'), isFalse);
    });

    test('formats touch down, move, and up with coordinate clamping', () {
      expect(
        QemuConsoleProtocol.formatTouchDown(120, 240),
        'event send EV_ABS:ABS_X:120 EV_ABS:ABS_Y:240 '
        'EV_KEY:BTN_TOUCH:1 EV_SYN:0:0',
      );
      expect(
        QemuConsoleProtocol.formatTouchMove(-10, 999),
        'event send EV_ABS:ABS_X:0 EV_ABS:ABS_Y:319 EV_SYN:0:0',
      );
      expect(
        QemuConsoleProtocol.formatTouchUp(999, -5),
        'event send EV_ABS:ABS_X:239 EV_ABS:ABS_Y:0 '
        'EV_KEY:BTN_TOUCH:0 EV_SYN:0:0',
      );
    });
  });

  group('QemuConsoleClient loopback', () {
    test('authenticates silently and sends status + key events', () async {
      final received = <String>[];
      final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);

      final serverSub = server.listen((socket) {
        socket.write(
          'Android Console: Authentication required\r\n'
          'Android Console: type \'help\' for a list of commands\r\n',
        );
        var buf = '';
        socket.listen((chunk) {
          buf += ascii.decode(chunk);
          while (buf.contains('\n')) {
            final idx = buf.indexOf('\n');
            final line = buf.substring(0, idx).trim();
            buf = buf.substring(idx + 1);
            if (line.isEmpty) continue;
            received.add(line);
            if (line == 'auth secret-test-token') {
              socket.write('OK\r\n');
            } else if (line == 'avd status') {
              socket.write('virtual device is running\r\nOK\r\n');
            } else if (line.startsWith('event send ')) {
              socket.write('OK\r\n');
            } else {
              socket.write('KO: unexpected\r\n');
            }
          }
        });
      });
      addTearDown(serverSub.cancel);

      final client = QemuConsoleClient(
        host: InternetAddress.loopbackIPv4.address,
        port: server.port,
        tokenLoader: () async => 'secret-test-token',
      );
      addTearDown(client.dispose);

      final status = await client.avdStatus();
      expect(status.ok, isTrue);
      expect(status.body, 'virtual device is running');

      final down = await client.sendKeyDown(HardwareButton.home);
      final up = await client.sendKeyUp(HardwareButton.home);
      expect(down.ok, isTrue);
      expect(up.ok, isTrue);

      expect(received, <String>[
        'auth secret-test-token',
        'avd status',
        'event send EV_KEY:KEY_HOME:1 EV_SYN:0:0',
        'event send EV_KEY:KEY_HOME:0 EV_SYN:0:0',
      ]);
    });

    test('never leaks token in auth failure error message', () async {
      final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);

      final serverSub = server.listen((socket) {
        socket.write(
          'Android Console: Authentication required\r\n'
          'Android Console: type \'help\' for a list of commands\r\n',
        );
        socket.listen((_) {
          socket.write('KO: authentication token does not match\r\n');
        });
      });
      addTearDown(serverSub.cancel);

      final client = QemuConsoleClient(
        host: InternetAddress.loopbackIPv4.address,
        port: server.port,
        tokenLoader: () async => 'DO_NOT_LEAK_TOKEN_VALUE',
      );
      addTearDown(client.dispose);

      await expectLater(
        () => client.connect(),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            isNot(contains('DO_NOT_LEAK_TOKEN_VALUE')),
          ),
        ),
      );
    });

    test('serializes concurrent touch, key, and ping commands in FIFO order', () async {
      final received = <String>[];
      final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);

      final serverSub = server.listen((socket) {
        socket.write(
          'Android Console: Authentication required\r\n'
          'Android Console: type \'help\' for a list of commands\r\n',
        );
        var buf = '';
        socket.listen((chunk) {
          buf += ascii.decode(chunk);
          while (buf.contains('\n')) {
            final idx = buf.indexOf('\n');
            final line = buf.substring(0, idx).trim();
            buf = buf.substring(idx + 1);
            if (line.isEmpty) continue;
            received.add(line);
            final delayMs = line.contains('BTN_TOUCH:1') ? 25 : 5;
            Future<void>.delayed(Duration(milliseconds: delayMs), () {
              if (line == 'avd status') {
                socket.write('virtual device is running\r\nOK\r\n');
              } else {
                socket.write('OK\r\n');
              }
            });
          }
        });
      });
      addTearDown(serverSub.cancel);

      final client = QemuConsoleClient(
        host: InternetAddress.loopbackIPv4.address,
        port: server.port,
        tokenLoader: () async => 'fifo-token',
      );
      addTearDown(client.dispose);

      final results = await Future.wait(<Future<QemuConsoleResponse>>[
        client.touchDown(10, 20),
        client.touchMove(30, 40),
        client.touchMove(50, 60),
        client.sendKeyDown(HardwareButton.menu),
        client.avdStatus(),
        client.touchUp(50, 60),
      ]);

      expect(results.every((r) => r.ok), isTrue);
      expect(received, <String>[
        'auth fifo-token',
        'event send EV_ABS:ABS_X:10 EV_ABS:ABS_Y:20 EV_KEY:BTN_TOUCH:1 EV_SYN:0:0',
        'event send EV_ABS:ABS_X:30 EV_ABS:ABS_Y:40 EV_SYN:0:0',
        'event send EV_ABS:ABS_X:50 EV_ABS:ABS_Y:60 EV_SYN:0:0',
        'event send EV_KEY:KEY_MENU:1 EV_SYN:0:0',
        'avd status',
        'event send EV_ABS:ABS_X:50 EV_ABS:ABS_Y:60 EV_KEY:BTN_TOUCH:0 EV_SYN:0:0',
      ]);
    });
  });
}
