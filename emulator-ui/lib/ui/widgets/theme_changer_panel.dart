import 'package:material_ui/material_ui.dart';

import '../../theme/theme_controller.dart';

/// Opens the animated Material 3 theme changer popover dialog.
Future<void> showThemeChangerDialog(
  BuildContext context, {
  required ThemeController controller,
}) {
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close theme panel',
    barrierColor: Colors.black54,
    transitionDuration: const Duration(milliseconds: 220),
    pageBuilder: (context, animation, secondaryAnimation) {
      return Center(
        child: Material(
          color: Colors.transparent,
          child: ThemeChangerPanel(controller: controller),
        ),
      );
    },
    transitionBuilder: (context, animation, secondaryAnimation, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.94, end: 1.0).animate(curved),
          child: child,
        ),
      );
    },
  );
}

/// Interactive Material 3 theme & accent color picker panel.
class ThemeChangerPanel extends StatefulWidget {
  const ThemeChangerPanel({
    super.key,
    required this.controller,
  });

  final ThemeController controller;

  @override
  State<ThemeChangerPanel> createState() => _ThemeChangerPanelState();
}

class _ThemeChangerPanelState extends State<ThemeChangerPanel> {
  late final TextEditingController _hexController;
  String? _errorText;
  Color? _previewColor;

  @override
  void initState() {
    super.initState();
    _hexController = TextEditingController(
      text: widget.controller.seedHex.substring(1),
    );
    _previewColor = widget.controller.seedColor;
  }

  @override
  void dispose() {
    _hexController.dispose();
    super.dispose();
  }

  void _onHexChanged(String value) {
    final cleaned = value.trim().replaceFirst('#', '');
    if (cleaned.isEmpty) {
      setState(() {
        _errorText = 'Enter 6 hex digits (e.g. 8E16DE)';
      });
      return;
    }
    final parsed = parseHexColor(cleaned);
    if (parsed == null) {
      setState(() {
        _errorText = 'Invalid hex color (use 0-9, A-F)';
      });
      return;
    }
    setState(() {
      _errorText = null;
      _previewColor = parsed;
    });
    widget.controller.setSeedColor(parsed);
  }

  void _selectPreset(AccentPreset preset) {
    widget.controller.setSeedColor(preset.color);
    final hex = formatHexColor(preset.color).substring(1);
    _hexController.value = TextEditingValue(
      text: hex,
      selection: TextSelection.collapsed(offset: hex.length),
    );
    setState(() {
      _errorText = null;
      _previewColor = preset.color;
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final theme = Theme.of(context);
        final scheme = theme.colorScheme;
        final currentRgb = widget.controller.seedColor.toARGB32();
        final preview = _previewColor ?? widget.controller.seedColor;

        return ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Card(
            color: scheme.surfaceContainerHigh,
            elevation: 8,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(24),
              side: BorderSide(
                color: scheme.outlineVariant.withValues(alpha: 0.5),
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.palette_outlined, color: scheme.primary),
                      const SizedBox(width: 10),
                      Text(
                        'Theme & Accent',
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const Spacer(),
                      IconButton(
                        tooltip: 'Close',
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Appearance',
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: SegmentedButton<ThemeMode>(
                      segments: const [
                        ButtonSegment<ThemeMode>(
                          value: ThemeMode.dark,
                          icon: Icon(Icons.dark_mode_outlined),
                          label: Text('Dark'),
                        ),
                        ButtonSegment<ThemeMode>(
                          value: ThemeMode.light,
                          icon: Icon(Icons.light_mode_outlined),
                          label: Text('Light'),
                        ),
                      ],
                      selected: <ThemeMode>{widget.controller.themeMode},
                      onSelectionChanged: (selection) {
                        widget.controller.setThemeMode(selection.first);
                      },
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'Accent Seed Color',
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: kAccentPresets.map((preset) {
                      final isSelected =
                          preset.color.toARGB32() == currentRgb;
                      return Tooltip(
                        message:
                            '${preset.name} (${formatHexColor(preset.color)})',
                        child: InkWell(
                          borderRadius: BorderRadius.circular(28),
                          onTap: () => _selectPreset(preset),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 220),
                            curve: Curves.easeOutCubic,
                            padding: const EdgeInsets.all(3),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: isSelected
                                    ? scheme.onSurface
                                    : Colors.transparent,
                                width: 2,
                              ),
                            ),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 220),
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                color: preset.color,
                                shape: BoxShape.circle,
                              ),
                              child: isSelected
                                  ? const Icon(
                                      Icons.check,
                                      color: Colors.white,
                                      size: 20,
                                    )
                                  : null,
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'Custom 6-digit Hex',
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        width: 44,
                        height: 44,
                        margin: const EdgeInsets.only(top: 2),
                        decoration: BoxDecoration(
                          color: preview,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: scheme.outlineVariant),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: _hexController,
                          maxLength: 7,
                          decoration: InputDecoration(
                            prefixText: '#',
                            hintText: '8E16DE',
                            counterText: '',
                            errorText: _errorText,
                            isDense: true,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onChanged: _onHexChanged,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
