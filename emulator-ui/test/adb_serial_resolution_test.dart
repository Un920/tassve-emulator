import 'package:flutter_test/flutter_test.dart';
import 'package:tassve_workbench/services/emulator_process_service.dart';

void main() {
  group('EmulatorProcessService.resolveAdbSerialDecision', () {
    test('prefers emulator-5554 when online and disconnects duplicate TCP', () {
      const devices = 'List of devices attached\r\n'
          'emulator-5554\tdevice\r\n'
          '127.0.0.1:5555\tdevice\r\n';
      final decision = EmulatorProcessService.resolveAdbSerialDecision(
        devices,
        consolePort: 5554,
        tcpPortOpen: true,
        tcpPortOpenDuration: const Duration(seconds: 20),
      );
      expect(decision.selectedSerial, 'emulator-5554');
      expect(decision.shouldDisconnectTcp, isTrue);
      expect(decision.shouldConnectTcp, isFalse);
    });

    test('never calls adb connect when emulator-5554 is offline', () {
      const devices = 'List of devices attached\n'
          'emulator-5554\toffline\n';
      final decision = EmulatorProcessService.resolveAdbSerialDecision(
        devices,
        consolePort: 5554,
        tcpPortOpen: true,
        tcpPortOpenDuration: const Duration(seconds: 30),
      );
      expect(decision.selectedSerial, isNull);
      expect(decision.shouldConnectTcp, isFalse);
      expect(decision.shouldDisconnectTcp, isFalse);
    });

    test('waits 10s with port open before connecting TCP fallback', () {
      const devices = 'List of devices attached\n';
      final early = EmulatorProcessService.resolveAdbSerialDecision(
        devices,
        consolePort: 5554,
        tcpPortOpen: true,
        tcpPortOpenDuration: const Duration(seconds: 5),
      );
      expect(early.shouldConnectTcp, isFalse);

      final ready = EmulatorProcessService.resolveAdbSerialDecision(
        devices,
        consolePort: 5554,
        tcpPortOpen: true,
        tcpPortOpenDuration: const Duration(seconds: 10),
      );
      expect(ready.shouldConnectTcp, isTrue);
      expect(ready.selectedSerial, isNull);
    });

    test('throttles repeated TCP connect attempts within 10s', () {
      const devices = 'List of devices attached\n';
      final throttled = EmulatorProcessService.resolveAdbSerialDecision(
        devices,
        consolePort: 5554,
        tcpPortOpen: true,
        tcpPortOpenDuration: const Duration(seconds: 15),
        sinceLastConnectAttempt: const Duration(seconds: 4),
      );
      expect(throttled.shouldConnectTcp, isFalse);

      final retry = EmulatorProcessService.resolveAdbSerialDecision(
        devices,
        consolePort: 5554,
        tcpPortOpen: true,
        tcpPortOpenDuration: const Duration(seconds: 25),
        sinceLastConnectAttempt: const Duration(seconds: 10),
      );
      expect(retry.shouldConnectTcp, isTrue);
    });

    test('reuses 127.0.0.1:5555 when online and emulator-5554 is absent', () {
      const devices = 'List of devices attached\n'
          '127.0.0.1:5555\tdevice\n';
      final decision = EmulatorProcessService.resolveAdbSerialDecision(
        devices,
        consolePort: 5554,
        tcpPortOpen: true,
        tcpPortOpenDuration: const Duration(seconds: 15),
      );
      expect(decision.selectedSerial, '127.0.0.1:5555');
      expect(decision.shouldConnectTcp, isFalse);
      expect(decision.shouldDisconnectTcp, isFalse);
    });
  });
}
