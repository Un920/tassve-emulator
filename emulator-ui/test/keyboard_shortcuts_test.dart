import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tassve_workbench/services/qemu_console_client.dart';
import 'package:tassve_workbench/ui/widgets/phone_stage.dart';

void main() {
  test('hardwareButtonForLogicalKey maps all 6 GT-S5570I shortcuts', () {
    expect(
      hardwareButtonForLogicalKey(LogicalKeyboardKey.escape),
      HardwareButton.back,
    );
    expect(
      hardwareButtonForLogicalKey(LogicalKeyboardKey.home),
      HardwareButton.home,
    );
    expect(
      hardwareButtonForLogicalKey(LogicalKeyboardKey.keyM),
      HardwareButton.menu,
    );
    expect(
      hardwareButtonForLogicalKey(LogicalKeyboardKey.keyP),
      HardwareButton.power,
    );
    expect(
      hardwareButtonForLogicalKey(LogicalKeyboardKey.arrowUp),
      HardwareButton.volumeUp,
    );
    expect(
      hardwareButtonForLogicalKey(LogicalKeyboardKey.equal),
      HardwareButton.volumeUp,
    );
    expect(
      hardwareButtonForLogicalKey(LogicalKeyboardKey.add),
      HardwareButton.volumeUp,
    );
    expect(
      hardwareButtonForLogicalKey(LogicalKeyboardKey.arrowDown),
      HardwareButton.volumeDown,
    );
    expect(
      hardwareButtonForLogicalKey(LogicalKeyboardKey.minus),
      HardwareButton.volumeDown,
    );
    expect(
      hardwareButtonForLogicalKey(LogicalKeyboardKey.keyZ),
      isNull,
    );
  });
}
