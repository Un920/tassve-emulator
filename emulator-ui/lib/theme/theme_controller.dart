import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../services/settings_service.dart';

/// Curated accent color swatch for the workbench Material 3 theme engine.
class AccentPreset {
  const AccentPreset({
    required this.name,
    required this.color,
  });

  final String name;
  final Color color;
}

/// Dark background surface tone preset.
enum DarkSurfaceTone {
  midnightAmethyst('Midnight Amethyst', 'Midnight', Color(0xFF100E15)),
  oledBlack('True OLED Black', 'OLED', Color(0xFF000000)),
  deepSlate('Deep Slate', 'Slate', Color(0xFF0C1118));

  const DarkSurfaceTone(this.label, this.shortLabel, this.baseColor);

  final String label;
  final String shortLabel;
  final Color baseColor;

  static DarkSurfaceTone fromName(String? raw) {
    for (final tone in values) {
      if (tone.name == raw) return tone;
    }
    return DarkSurfaceTone.midnightAmethyst;
  }
}

/// Display upscaling filter mode wired directly to `canvas.drawImageRect`.
enum DisplayRenderMode {
  crisp('Crisp', 'Nearest-neighbor pixels (zero interpolation blur)', ui.FilterQuality.none),
  bicubic('Bicubic', 'Mitchell-Netravali cubic interpolation', ui.FilterQuality.high),
  smooth('Smooth', 'Standard bilinear interpolation', ui.FilterQuality.low);

  const DisplayRenderMode(this.label, this.description, this.filterQuality);

  final String label;
  final String description;
  final ui.FilterQuality filterQuality;

  static DisplayRenderMode fromName(String? raw) {
    for (final mode in values) {
      if (mode.name == raw) return mode;
    }
    return DisplayRenderMode.crisp;
  }
}

/// UI animation speed profile.
enum MotionSpeed {
  normal('Normal', 1.0),
  snappy('Snappy', 0.55),
  reduced('Reduced', 0.0);

  const MotionSpeed(this.label, this.scale);

  final String label;
  final double scale;

  Duration scaleDuration(Duration base) {
    if (scale <= 0) return const Duration(milliseconds: 16);
    return Duration(milliseconds: (base.inMilliseconds * scale).round());
  }

  static MotionSpeed fromName(String? raw) {
    for (final speed in values) {
      if (speed.name == raw) return speed;
    }
    return MotionSpeed.normal;
  }
}

/// Default Material 3 seed color (purple).
const Color kDefaultSeedColor = Color(0xFF8E16DE);

/// Curated accent color swatches exposed in the theme changer panel.
const List<AccentPreset> kAccentPresets = <AccentPreset>[
  AccentPreset(name: 'Purple', color: kDefaultSeedColor),
  AccentPreset(name: 'Pixel Blue', color: Color(0xFF1A73E8)),
  AccentPreset(name: 'Teal', color: Color(0xFF00897B)),
  AccentPreset(name: 'Emerald', color: Color(0xFF10B981)),
  AccentPreset(name: 'Rose', color: Color(0xFFE11D48)),
  AccentPreset(name: 'Amber', color: Color(0xFFF59E0B)),
];

final RegExp _hexSixDigitPattern = RegExp(r'^[0-9A-Fa-f]{6}$');

/// Parses a 6-digit RGB hex string (with optional leading `#`).
/// Returns `null` when the input is not a valid 6-digit hex color.
Color? parseHexColor(String input) {
  final trimmed = input.trim();
  final normalized = trimmed.startsWith('#') ? trimmed.substring(1) : trimmed;
  if (!_hexSixDigitPattern.hasMatch(normalized)) {
    return null;
  }
  final rgb = int.parse(normalized, radix: 16);
  return Color(0xFF000000 | rgb);
}

/// Formats a [Color] as an uppercase `#RRGGBB` string.
String formatHexColor(Color color) {
  final rgb = color.toARGB32() & 0x00FFFFFF;
  return '#${rgb.toRadixString(16).padLeft(6, '0').toUpperCase()}';
}

/// Manages Material 3 theme mode, accent seed, custom swatches, dark surface
/// tone, display backlight glow, rendering sharpness, and motion speed.
class ThemeController extends ChangeNotifier {
  ThemeController({
    ThemeMode initialMode = ThemeMode.dark,
    Color initialSeedColor = kDefaultSeedColor,
    this.settingsStore,
  })  : _themeMode = initialMode,
        _seedColor = initialSeedColor {
    if (settingsStore != null) {
      loadFromStore();
    }
  }

  final WorkbenchSettingsStore? settingsStore;

  ThemeMode _themeMode;
  Color _seedColor;
  List<String> _customSwatches = <String>[];
  DarkSurfaceTone _surfaceTone = DarkSurfaceTone.midnightAmethyst;
  bool _backlightGlowEnabled = true;
  double _backlightGlowIntensity = 0.65;
  DisplayRenderMode _displayRenderMode = DisplayRenderMode.crisp;
  MotionSpeed _motionSpeed = MotionSpeed.normal;

  ThemeMode get themeMode => _themeMode;
  Color get seedColor => _seedColor;
  bool get isDarkMode => _themeMode == ThemeMode.dark;
  String get seedHex => formatHexColor(_seedColor);
  List<String> get customSwatches => List<String>.unmodifiable(_customSwatches);
  DarkSurfaceTone get surfaceTone => _surfaceTone;
  bool get backlightGlowEnabled => _backlightGlowEnabled;
  double get backlightGlowIntensity => _backlightGlowIntensity;
  DisplayRenderMode get displayRenderMode => _displayRenderMode;
  MotionSpeed get motionSpeed => _motionSpeed;

  Duration get themeAnimationDuration =>
      _motionSpeed.scaleDuration(const Duration(milliseconds: 350));

  Duration scaleDuration(Duration base) => _motionSpeed.scaleDuration(base);

  void loadFromStore() {
    final store = settingsStore;
    if (store == null) return;
    final data = store.loadSync();
    if (data.isEmpty) return;

    final modeRaw = data['themeMode']?.toString();
    if (modeRaw == 'light') {
      _themeMode = ThemeMode.light;
    } else if (modeRaw == 'dark') {
      _themeMode = ThemeMode.dark;
    }

    final seedRaw = data['seedHex']?.toString();
    if (seedRaw != null) {
      final parsed = parseHexColor(seedRaw);
      if (parsed != null) {
        _seedColor = parsed;
      }
    }

    final swatchesRaw = data['customSwatches'];
    if (swatchesRaw is List) {
      final loaded = <String>[];
      for (final item in swatchesRaw) {
        final parsed = parseHexColor(item?.toString() ?? '');
        if (parsed != null) {
          final hex = formatHexColor(parsed);
          if (!loaded.contains(hex)) {
            loaded.add(hex);
          }
        }
      }
      _customSwatches = loaded;
    }

    _surfaceTone = DarkSurfaceTone.fromName(data['surfaceTone']?.toString());

    if (data['backlightGlowEnabled'] is bool) {
      _backlightGlowEnabled = data['backlightGlowEnabled'] as bool;
    }
    if (data['backlightGlowIntensity'] is num) {
      _backlightGlowIntensity =
          (data['backlightGlowIntensity'] as num).toDouble().clamp(0.0, 1.0);
    }

    _displayRenderMode =
        DisplayRenderMode.fromName(data['displayRenderMode']?.toString());
    _motionSpeed = MotionSpeed.fromName(data['motionSpeed']?.toString());
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'themeMode': _themeMode == ThemeMode.light ? 'light' : 'dark',
      'seedHex': seedHex,
      'customSwatches': _customSwatches,
      'surfaceTone': _surfaceTone.name,
      'backlightGlowEnabled': _backlightGlowEnabled,
      'backlightGlowIntensity':
          double.parse(_backlightGlowIntensity.toStringAsFixed(2)),
      'displayRenderMode': _displayRenderMode.name,
      'motionSpeed': _motionSpeed.name,
    };
  }

  void _persist() {
    settingsStore?.saveSync(toJson());
  }

  ThemeData buildTheme(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final baseScheme = ColorScheme.fromSeed(
      seedColor: _seedColor,
      brightness: brightness,
      dynamicSchemeVariant: DynamicSchemeVariant.fidelity,
    );

    final ColorScheme scheme;
    if (isDark) {
      final base = _surfaceTone.baseColor;
      final isOled = _surfaceTone == DarkSurfaceTone.oledBlack;
      final surfaceLowest =
          isOled ? const Color(0xFF000000) : Color.lerp(base, Colors.black, 0.25)!;
      final surfaceLow = isOled
          ? const Color(0xFF09090B)
          : Color.lerp(base, Colors.white, 0.04)!;
      final surfaceContainer = isOled
          ? const Color(0xFF101014)
          : Color.lerp(base, Colors.white, 0.07)!;
      final surfaceHigh = isOled
          ? const Color(0xFF16161C)
          : Color.lerp(base, Colors.white, 0.11)!;
      final surfaceHighest = isOled
          ? const Color(0xFF1E1E26)
          : Color.lerp(base, Colors.white, 0.15)!;

      scheme = baseScheme.copyWith(
        surface: base,
        surfaceContainerLowest: surfaceLowest,
        surfaceContainerLow: surfaceLow,
        surfaceContainer: surfaceContainer,
        surfaceContainerHigh: surfaceHigh,
        surfaceContainerHighest: surfaceHighest,
      );
    } else {
      scheme = baseScheme;
    }

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      brightness: brightness,
      scaffoldBackgroundColor: scheme.surface,
      cardTheme: CardThemeData(
        elevation: 0,
        color: isDark
            ? Color.alphaBlend(
                scheme.primary.withValues(alpha: 0.045),
                scheme.surfaceContainerLow,
              )
            : Color.alphaBlend(
                scheme.primary.withValues(alpha: 0.025),
                scheme.surfaceContainerLow,
              ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(
            color: scheme.primary.withValues(alpha: isDark ? 0.24 : 0.18),
          ),
        ),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: scheme.surfaceContainerLowest,
        indicatorColor: scheme.primary,
        selectedIconTheme: IconThemeData(color: scheme.onPrimary),
        unselectedIconTheme: IconThemeData(color: scheme.onSurfaceVariant),
        selectedLabelTextStyle: TextStyle(
          color: scheme.primary,
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
        unselectedLabelTextStyle: TextStyle(
          color: scheme.onSurfaceVariant,
          fontSize: 11,
          fontWeight: FontWeight.w500,
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) {
              return scheme.primary;
            }
            return null;
          }),
          foregroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) {
              return scheme.onPrimary;
            }
            return scheme.onSurfaceVariant;
          }),
          side: WidgetStatePropertyAll(
            BorderSide(
              color: scheme.primary.withValues(alpha: isDark ? 0.4 : 0.3),
            ),
          ),
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: scheme.primary,
        linearTrackColor: scheme.primary.withValues(alpha: 0.14),
      ),
    );
  }

  void setThemeMode(ThemeMode mode) {
    if (_themeMode == mode) return;
    _themeMode = mode;
    _persist();
    notifyListeners();
  }

  void toggleThemeMode() {
    setThemeMode(isDarkMode ? ThemeMode.light : ThemeMode.dark);
  }

  void setSeedColor(Color color) {
    final opaque = Color(0xFF000000 | (color.toARGB32() & 0x00FFFFFF));
    if (_seedColor.toARGB32() == opaque.toARGB32()) return;
    _seedColor = opaque;
    _persist();
    notifyListeners();
  }

  /// Parses and applies a 6-digit hex color string.
  /// Returns `true` if valid and applied, `false` otherwise.
  bool trySetHexColor(String input) {
    final parsed = parseHexColor(input);
    if (parsed == null) return false;
    setSeedColor(parsed);
    return true;
  }

  /// Saves a valid 6-digit hex color into the persistent custom swatches row
  /// and applies it as the active seed color.
  bool saveCustomSwatch(String input) {
    final parsed = parseHexColor(input);
    if (parsed == null) return false;
    final hex = formatHexColor(parsed);
    _seedColor = parsed;
    if (!_customSwatches.contains(hex) &&
        !kAccentPresets.any((p) => formatHexColor(p.color) == hex)) {
      _customSwatches = <String>[..._customSwatches, hex];
    }
    _persist();
    notifyListeners();
    return true;
  }

  void removeCustomSwatch(String hex) {
    final normalized = hex.toUpperCase();
    final updated = _customSwatches
        .where((s) => s.toUpperCase() != normalized)
        .toList();
    if (updated.length == _customSwatches.length) return;
    _customSwatches = updated;
    _persist();
    notifyListeners();
  }

  void setSurfaceTone(DarkSurfaceTone tone) {
    if (_surfaceTone == tone) return;
    _surfaceTone = tone;
    _persist();
    notifyListeners();
  }

  void setBacklightGlowEnabled(bool enabled) {
    if (_backlightGlowEnabled == enabled) return;
    _backlightGlowEnabled = enabled;
    _persist();
    notifyListeners();
  }

  void setBacklightGlowIntensity(double intensity) {
    final clamped = intensity.clamp(0.0, 1.0);
    if ((_backlightGlowIntensity - clamped).abs() < 0.001) return;
    _backlightGlowIntensity = clamped;
    _persist();
    notifyListeners();
  }

  void setDisplayRenderMode(DisplayRenderMode mode) {
    if (_displayRenderMode == mode) return;
    _displayRenderMode = mode;
    _persist();
    notifyListeners();
  }

  void setMotionSpeed(MotionSpeed speed) {
    if (_motionSpeed == speed) return;
    _motionSpeed = speed;
    _persist();
    notifyListeners();
  }

  void resetToDefaults() {
    _themeMode = ThemeMode.dark;
    _seedColor = kDefaultSeedColor;
    _customSwatches = <String>[];
    _surfaceTone = DarkSurfaceTone.midnightAmethyst;
    _backlightGlowEnabled = true;
    _backlightGlowIntensity = 0.65;
    _displayRenderMode = DisplayRenderMode.crisp;
    _motionSpeed = MotionSpeed.normal;
    _persist();
    notifyListeners();
  }
}
