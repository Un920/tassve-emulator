import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tassve_workbench/services/settings_service.dart';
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
      expect(controller.surfaceTone, DarkSurfaceTone.midnightAmethyst);
      expect(controller.backlightGlowEnabled, isTrue);
      expect(controller.displayRenderMode, DisplayRenderMode.crisp);
      expect(controller.motionSpeed, MotionSpeed.normal);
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

    test('persists custom hex swatch and all settings across reload', () {
      final tempDir = Directory.systemTemp.createTempSync('tassve_settings_');
      try {
        final path = '${tempDir.path}${Platform.pathSeparator}settings.json';
        final store = WorkbenchSettingsStore(path);

        final first = ThemeController(settingsStore: store);
        expect(first.saveCustomSwatch('#3B82F6'), isTrue);
        expect(first.saveCustomSwatch('nothex'), isFalse);
        first.setThemeMode(ThemeMode.light);
        first.setSurfaceTone(DarkSurfaceTone.oledBlack);
        first.setBacklightGlowEnabled(false);
        first.setBacklightGlowIntensity(0.4);
        first.setDisplayRenderMode(DisplayRenderMode.bicubic);
        first.setMotionSpeed(MotionSpeed.snappy);

        final reloaded = ThemeController(settingsStore: store);
        expect(reloaded.seedHex, '#3B82F6');
        expect(reloaded.customSwatches, contains('#3B82F6'));
        expect(reloaded.themeMode, ThemeMode.light);
        expect(reloaded.surfaceTone, DarkSurfaceTone.oledBlack);
        expect(reloaded.backlightGlowEnabled, isFalse);
        expect(reloaded.backlightGlowIntensity, closeTo(0.4, 0.01));
        expect(reloaded.displayRenderMode, DisplayRenderMode.bicubic);
        expect(reloaded.motionSpeed, MotionSpeed.snappy);

        reloaded.removeCustomSwatch('#3b82f6');
        final afterDelete = ThemeController(settingsStore: store);
        expect(afterDelete.customSwatches, isEmpty);

        afterDelete.resetToDefaults();
        final afterReset = ThemeController(settingsStore: store);
        expect(afterReset.seedHex, '#8E16DE');
        expect(afterReset.themeMode, ThemeMode.dark);
        expect(afterReset.backlightGlowEnabled, isTrue);
        expect(afterReset.displayRenderMode, DisplayRenderMode.crisp);
        expect(afterReset.motionSpeed, MotionSpeed.normal);
      } finally {
        tempDir.deleteSync(recursive: true);
      }
    });
  });
}
