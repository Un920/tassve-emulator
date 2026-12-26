import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tassve_workbench/theme/theme_controller.dart';

void main() {
  group('Hex color helpers', () {
    test('parseHexColor accepts valid 6-digit hex with or without hash', () {
      expect(parseHexColor('#8E16DE')?.toARGB32(), 0xFF8E16DE);
      expect(parseHexColor('8e16de')?.toARGB32(), 0xFF8E16DE);
      expect(parseHexColor('  #1a73e8  ')?.toARGB32(), 0xFF1A73E8);
    });

    test('parseHexColor rejects invalid values', () {
      expect(parseHexColor(''), isNull);
      expect(parseHexColor('#FFF'), isNull);
      expect(parseHexColor('12345'), isNull);
      expect(parseHexColor('1234567'), isNull);
      expect(parseHexColor('GGGGGG'), isNull);
      expect(parseHexColor('#FF8E16DE'), isNull);
    });

    test('formatHexColor returns uppercase #RRGGBB', () {
      expect(formatHexColor(const Color(0xFF8E16DE)), '#8E16DE');
      expect(formatHexColor(const Color(0xFF00897B)), '#00897B');
    });
  });

  group('ThemeController', () {
    test('defaults to dark mode and #8E16DE seed color', () {
      final controller = ThemeController();
      expect(controller.themeMode, ThemeMode.dark);
      expect(controller.isDarkMode, isTrue);
      expect(controller.seedHex, '#8E16DE');
      expect(controller.seedColor.toARGB32(), 0xFF8E16DE);
    });

    test('toggleThemeMode switches between dark and light', () {
      final controller = ThemeController();
      var notifications = 0;
      controller.addListener(() => notifications++);

      controller.toggleThemeMode();
      expect(controller.themeMode, ThemeMode.light);
      expect(controller.isDarkMode, isFalse);

      controller.toggleThemeMode();
      expect(controller.themeMode, ThemeMode.dark);
      expect(notifications, 2);
    });

    test('trySetHexColor updates seed color only on valid input', () {
      final controller = ThemeController();
      expect(controller.trySetHexColor('bad'), isFalse);
      expect(controller.seedHex, '#8E16DE');

      expect(controller.trySetHexColor('#10b981'), isTrue);
      expect(controller.seedHex, '#10B981');

      final theme = controller.buildTheme(Brightness.dark);
      expect(theme.useMaterial3, isTrue);
      expect(theme.brightness, Brightness.dark);
    });
  });
}
