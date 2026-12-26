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
  });
}
