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
    transitionDuration: controller.scaleDuration(
      const Duration(milliseconds: 220),
    ),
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

/// Interactive Material 3 theme, accent, surface tone, display glow, sharpness,
/// and motion settings panel (fully persisted to JSON outside Git).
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

  void _syncHexField(Color color) {
    final hex = formatHexColor(color).substring(1);
    _hexController.value = TextEditingValue(
      text: hex,
      selection: TextSelection.collapsed(offset: hex.length),
    );
    setState(() {
      _errorText = null;
      _previewColor = color;
    });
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

  void _saveHexSwatch() {
    final ok = widget.controller.saveCustomSwatch(_hexController.text);
    if (!ok) {
      setState(() {
        _errorText = 'Enter valid 6-digit hex before saving';
      });
      return;
    }
    _syncHexField(widget.controller.seedColor);
  }

  void _selectColor(Color color) {
    widget.controller.setSeedColor(color);
    _syncHexField(color);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final ctrl = widget.controller;
        final theme = Theme.of(context);
        final scheme = theme.colorScheme;
        final currentRgb = ctrl.seedColor.toARGB32();
        final preview = _previewColor ?? ctrl.seedColor;
        final customSwatches = ctrl.customSwatches;

        return ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460, maxHeight: 590),
          child: Card(
            color: scheme.surfaceContainerHigh,
            elevation: 8,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(24),
              side: BorderSide(
                color: scheme.primary.withValues(alpha: 0.28),
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(22, 18, 22, 16),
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
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const Spacer(),
                      TextButton.icon(
                        onPressed: () {
                          ctrl.resetToDefaults();
                          _syncHexField(ctrl.seedColor);
                        },
                        icon: const Icon(Icons.restart_alt, size: 16),
                        label: const Text('Reset'),
                      ),
                      IconButton(
                        tooltip: 'Close',
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Flexible(
                    child: SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _SectionLabel('Appearance'),
                          const SizedBox(height: 6),
                          SizedBox(
                            width: double.infinity,
                            child: SegmentedButton<ThemeMode>(
                              segments: const [
                                ButtonSegment<ThemeMode>(
                                  value: ThemeMode.dark,
                                  icon: Icon(Icons.dark_mode_outlined, size: 17),
                                  label: Text('Dark'),
                                ),
                                ButtonSegment<ThemeMode>(
                                  value: ThemeMode.light,
                                  icon: Icon(Icons.light_mode_outlined, size: 17),
                                  label: Text('Light'),
                                ),
                              ],
                              selected: <ThemeMode>{ctrl.themeMode},
                              onSelectionChanged: (sel) =>
                                  ctrl.setThemeMode(sel.first),
                            ),
                          ),
                          if (ctrl.isDarkMode) ...[
                            const SizedBox(height: 14),
                            _SectionLabel('Dark Surface Tone'),
                            const SizedBox(height: 6),
                            SizedBox(
                              width: double.infinity,
                              child: SegmentedButton<DarkSurfaceTone>(
                                showSelectedIcon: false,
                                segments: DarkSurfaceTone.values
                                    .map(
                                      (tone) => ButtonSegment<DarkSurfaceTone>(
                                        value: tone,
                                        label: Text(tone.shortLabel),
                                      ),
                                    )
                                    .toList(),
                                selected: <DarkSurfaceTone>{ctrl.surfaceTone},
                                onSelectionChanged: (sel) =>
                                    ctrl.setSurfaceTone(sel.first),
                              ),
                            ),
                          ],
                          const SizedBox(height: 16),
                          _SectionLabel('Accent Seed Color'),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 10,
                            runSpacing: 8,
                            children: kAccentPresets.map((preset) {
                              final isSelected =
                                  preset.color.toARGB32() == currentRgb;
                              return _ColorSwatchCircle(
                                color: preset.color,
                                tooltip:
                                    '${preset.name} (${formatHexColor(preset.color)})',
                                isSelected: isSelected,
                                ringColor: scheme.onSurface,
                                duration: ctrl.scaleDuration(
                                  const Duration(milliseconds: 220),
                                ),
                                onTap: () => _selectColor(preset.color),
                              );
                            }).toList(),
                          ),
                          if (customSwatches.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            _SectionLabel('Saved Custom Swatches'),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: customSwatches.map((hex) {
                                final color =
                                    parseHexColor(hex) ?? kDefaultSeedColor;
                                final isSelected =
                                    color.toARGB32() == currentRgb;
                                return GestureDetector(
                                  onSecondaryTap: () =>
                                      ctrl.removeCustomSwatch(hex),
                                  child: Stack(
                                    clipBehavior: Clip.none,
                                    children: [
                                      _ColorSwatchCircle(
                                        color: color,
                                        tooltip: '$hex (right-click to remove)',
                                        isSelected: isSelected,
                                        ringColor: scheme.onSurface,
                                        duration: ctrl.scaleDuration(
                                          const Duration(milliseconds: 200),
                                        ),
                                        onTap: () => _selectColor(color),
                                      ),
                                      Positioned(
                                        right: -2,
                                        top: -2,
                                        child: InkWell(
                                          borderRadius:
                                              BorderRadius.circular(10),
                                          onTap: () =>
                                              ctrl.removeCustomSwatch(hex),
                                          child: Container(
                                            width: 16,
                                            height: 16,
                                            decoration: BoxDecoration(
                                              color: scheme.surfaceContainerHighest,
                                              shape: BoxShape.circle,
                                              border: Border.all(
                                                color: scheme.outlineVariant,
                                              ),
                                            ),
                                            child: Icon(
                                              Icons.close,
                                              size: 10,
                                              color: scheme.onSurface,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              }).toList(),
                            ),
                          ],
                          const SizedBox(height: 14),
                          _SectionLabel('Custom 6-digit Hex'),
                          const SizedBox(height: 6),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              AnimatedContainer(
                                duration: ctrl.scaleDuration(
                                  const Duration(milliseconds: 200),
                                ),
                                width: 40,
                                height: 40,
                                margin: const EdgeInsets.only(top: 1),
                                decoration: BoxDecoration(
                                  color: preview,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: scheme.outlineVariant,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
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
                                  onSubmitted: (_) => _saveHexSwatch(),
                                ),
                              ),
                              const SizedBox(width: 8),
                              FilledButton.icon(
                                onPressed: _saveHexSwatch,
                                icon: const Icon(Icons.add, size: 17),
                                label: const Text('Save'),
                                style: FilledButton.styleFrom(
                                  minimumSize: const Size(0, 42),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          Divider(
                            height: 1,
                            color: scheme.outlineVariant.withValues(alpha: 0.35),
                          ),
                          const SizedBox(height: 14),
                          Row(
                            children: [
                              _SectionLabel('Display Backlight Glow'),
                              const Spacer(),
                              Switch.adaptive(
                                value: ctrl.backlightGlowEnabled,
                                onChanged: ctrl.setBacklightGlowEnabled,
                              ),
                            ],
                          ),
                          if (ctrl.backlightGlowEnabled)
                            Row(
                              children: [
                                Expanded(
                                  child: Slider(
                                    value: ctrl.backlightGlowIntensity,
                                    min: 0.0,
                                    max: 1.0,
                                    divisions: 20,
                                    onChanged: ctrl.setBacklightGlowIntensity,
                                  ),
                                ),
                                SizedBox(
                                  width: 40,
                                  child: Text(
                                    '${(ctrl.backlightGlowIntensity * 100).round()}%',
                                    textAlign: TextAlign.right,
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      fontFamily: 'Consolas',
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          const SizedBox(height: 10),
                          _SectionLabel('Display Rendering'),
                          const SizedBox(height: 6),
                          SizedBox(
                            width: double.infinity,
                            child: SegmentedButton<DisplayRenderMode>(
                              showSelectedIcon: false,
                              segments: DisplayRenderMode.values
                                  .map(
                                    (m) => ButtonSegment<DisplayRenderMode>(
                                      value: m,
                                      label: Text(m.label),
                                      tooltip: m.description,
                                    ),
                                  )
                                  .toList(),
                              selected: <DisplayRenderMode>{
                                ctrl.displayRenderMode,
                              },
                              onSelectionChanged: (sel) =>
                                  ctrl.setDisplayRenderMode(sel.first),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            ctrl.displayRenderMode.description,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                              fontSize: 11.5,
                            ),
                          ),
                          const SizedBox(height: 14),
                          _SectionLabel('UI Motion Speed'),
                          const SizedBox(height: 6),
                          SizedBox(
                            width: double.infinity,
                            child: SegmentedButton<MotionSpeed>(
                              showSelectedIcon: false,
                              segments: MotionSpeed.values
                                  .map(
                                    (s) => ButtonSegment<MotionSpeed>(
                                      value: s,
                                      label: Text(s.label),
                                    ),
                                  )
                                  .toList(),
                              selected: <MotionSpeed>{ctrl.motionSpeed},
                              onSelectionChanged: (sel) =>
                                  ctrl.setMotionSpeed(sel.first),
                            ),
                          ),
                        ],
                      ),
                    ),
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

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Text(
      text,
      style: theme.textTheme.labelLarge?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
        fontWeight: FontWeight.w600,
      ),
    );
  }
}

class _ColorSwatchCircle extends StatelessWidget {
  const _ColorSwatchCircle({
    required this.color,
    required this.tooltip,
    required this.isSelected,
    required this.ringColor,
    required this.duration,
    required this.onTap,
  });

  final Color color;
  final String tooltip;
  final bool isSelected;
  final Color ringColor;
  final Duration duration;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        borderRadius: BorderRadius.circular(28),
        onTap: onTap,
        child: AnimatedContainer(
          duration: duration,
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: isSelected ? ringColor : Colors.transparent,
              width: 2,
            ),
          ),
          child: AnimatedContainer(
            duration: duration,
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
            ),
            child: isSelected
                ? const Icon(
                    Icons.check,
                    color: Colors.white,
                    size: 18,
                  )
                : null,
          ),
        ),
      ),
    );
  }
}
