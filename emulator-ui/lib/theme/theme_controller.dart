import 'package:material_ui/material_ui.dart';

/// Curated accent color swatch for the workbench Material 3 theme engine.
class AccentPreset {
  const AccentPreset({
    required this.name,
    required this.color,
  });

  final String name;
  final Color color;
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

/// Manages Material 3 theme mode (Dark/Light) and dynamic seed color.
class ThemeController extends ChangeNotifier {
  ThemeController({
    ThemeMode initialMode = ThemeMode.dark,
    Color initialSeedColor = kDefaultSeedColor,
  })  : _themeMode = initialMode,
        _seedColor = initialSeedColor;

  ThemeMode _themeMode;
  Color _seedColor;

  ThemeMode get themeMode => _themeMode;
  Color get seedColor => _seedColor;
  bool get isDarkMode => _themeMode == ThemeMode.dark;
  String get seedHex => formatHexColor(_seedColor);

  ThemeData buildTheme(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final scheme = ColorScheme.fromSeed(
      seedColor: _seedColor,
      brightness: brightness,
      dynamicSchemeVariant: DynamicSchemeVariant.fidelity,
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      brightness: brightness,
      scaffoldBackgroundColor: scheme.surface,
      cardTheme: CardThemeData(
        elevation: 0,
        color: isDark
            ? Color.alphaBlend(
                scheme.primary.withValues(alpha: 0.04),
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
    if (_themeMode == mode) {
      return;
    }
    _themeMode = mode;
    notifyListeners();
  }

  void toggleThemeMode() {
    setThemeMode(isDarkMode ? ThemeMode.light : ThemeMode.dark);
  }

  void setSeedColor(Color color) {
    final opaque = Color(0xFF000000 | (color.toARGB32() & 0x00FFFFFF));
    if (_seedColor.toARGB32() == opaque.toARGB32()) {
      return;
    }
    _seedColor = opaque;
    notifyListeners();
  }

  /// Parses and applies a 6-digit hex color string.
  /// Returns `true` if valid and applied, `false` otherwise.
  bool trySetHexColor(String input) {
    final parsed = parseHexColor(input);
    if (parsed == null) {
      return false;
    }
    setSeedColor(parsed);
    return true;
  }
}
