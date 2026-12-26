import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../services/emulator_process_service.dart';
import '../../services/qemu_console_client.dart';

/// Always-pinned left GT-S5570I device stage with lifecycle controls,
/// animated status pill, 2x/3x scale toggle, and 6 tactile QEMU hardware keys.
class PhoneStage extends StatefulWidget {
  const PhoneStage({
    super.key,
    required this.emulatorService,
  });

  final EmulatorProcessService emulatorService;

  @override
  State<PhoneStage> createState() => _PhoneStageState();
}

class _PhoneStageState extends State<PhoneStage>
    with SingleTickerProviderStateMixin {
  int _scaleFactor = 2; // 2x (480x640) or 3x (720x960)
  late final AnimationController _pulseController;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 950),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  Color _stateColor(BuildContext context, EmulatorState state) {
    final scheme = Theme.of(context).colorScheme;
    switch (state) {
      case EmulatorState.stopped:
        return scheme.outline;
      case EmulatorState.starting:
      case EmulatorState.booting:
        return const Color(0xFFF59E0B);
      case EmulatorState.running:
        return const Color(0xFF10B981);
      case EmulatorState.stopping:
        return scheme.tertiary;
      case EmulatorState.error:
        return scheme.error;
    }
  }

  void _sendKey(HardwareButton button, bool pressed) {
    unawaited(widget.emulatorService.sendHardwareKey(button, pressed: pressed));
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.emulatorService,
      builder: (context, _) {
        final service = widget.emulatorService;
        final state = service.state;
        final theme = Theme.of(context);
        final scheme = theme.colorScheme;
        final statusColor = _stateColor(context, state);

        final canStart =
            state == EmulatorState.stopped || state == EmulatorState.error;
        final canStop = state == EmulatorState.running ||
            state == EmulatorState.booting ||
            state == EmulatorState.starting;
        final canRestart = state == EmulatorState.running ||
            state == EmulatorState.booting;

        return LayoutBuilder(
          builder: (context, constraints) {
            // Compute target viewport size (exact 240:320 = 3:4 aspect ratio)
            // clamped cleanly to available stage width & height.
            final desiredWidth = _scaleFactor == 2 ? 480.0 : 720.0;
            final desiredHeight = _scaleFactor == 2 ? 640.0 : 960.0;

            const chromeHeight = 205.0;
            const chromeWidth = 112.0;

            final maxScreenHeight = math.max(240.0, constraints.maxHeight - chromeHeight);
            final maxScreenWidth = math.max(180.0, constraints.maxWidth - chromeWidth);

            final widthScale = maxScreenWidth / desiredWidth;
            final heightScale = maxScreenHeight / desiredHeight;
            final clampFactor = math.min(1.0, math.min(widthScale, heightScale));

            final screenWidth = desiredWidth * clampFactor;
            final screenHeight = desiredHeight * clampFactor;
            final isClamped = clampFactor < 0.99;

            return Container(
              color: scheme.surfaceContainerLowest,
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
              child: Column(
                children: [
                  _TopControlBar(
                    state: state,
                    statusColor: statusColor,
                    pulseAnimation: _pulseController,
                    canStart: canStart,
                    canStop: canStop,
                    canRestart: canRestart,
                    scaleFactor: _scaleFactor,
                    onStart: () => unawaited(service.start()),
                    onStop: () => unawaited(service.stop()),
                    onRestart: () => unawaited(service.restart()),
                    onScaleChanged: (scale) => setState(() {
                      _scaleFactor = scale;
                    }),
                  ),
                  const SizedBox(height: 10),
                  Expanded(
                    child: Center(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          // Left bezel edge: Volume Up / Down rocker
                          Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _SideEdgeButton(
                                label: 'VOL+',
                                tooltip:
                                    'Volume Up (${HardwareButton.volumeUp.evKeyName})',
                                icon: Icons.volume_up,
                                isLeft: true,
                                onKeyChanged: (pressed) =>
                                    _sendKey(HardwareButton.volumeUp, pressed),
                              ),
                              const SizedBox(height: 6),
                              _SideEdgeButton(
                                label: 'VOL−',
                                tooltip:
                                    'Volume Down (${HardwareButton.volumeDown.evKeyName})',
                                icon: Icons.volume_down,
                                isLeft: true,
                                onKeyChanged: (pressed) =>
                                    _sendKey(HardwareButton.volumeDown, pressed),
                              ),
                            ],
                          ),
                          // Main GT-S5570I bezel body
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 280),
                            curve: Curves.easeOutCubic,
                            padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
                            decoration: BoxDecoration(
                              color: const Color(0xFF141418),
                              borderRadius: BorderRadius.circular(30),
                              border: Border.all(
                                color: scheme.outlineVariant.withValues(alpha: 0.55),
                                width: 1.5,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.32),
                                  blurRadius: 24,
                                  offset: const Offset(0, 10),
                                ),
                              ],
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                // Earpiece & branding strip
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      width: 44,
                                      height: 5,
                                      decoration: BoxDecoration(
                                        color: const Color(0xFF2B2B33),
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Text(
                                      'GT-S5570I',
                                      style: theme.textTheme.labelSmall?.copyWith(
                                        color: Colors.white54,
                                        letterSpacing: 1.4,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                // Exact 240:320 (3:4) display viewport
                                AnimatedContainer(
                                  duration: const Duration(milliseconds: 280),
                                  curve: Curves.easeOutCubic,
                                  width: screenWidth,
                                  height: screenHeight,
                                  decoration: BoxDecoration(
                                    color: scheme.surfaceContainerHighest
                                        .withValues(alpha: 0.25),
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(
                                      color: statusColor.withValues(alpha: 0.55),
                                      width: 1.2,
                                    ),
                                  ),
                                  child: _ViewportOverlay(
                                    service: service,
                                    statusColor: statusColor,
                                    scaleFactor: _scaleFactor,
                                    isClamped: isClamped,
                                  ),
                                ),
                                const SizedBox(height: 10),
                                // Bottom bezel hardware row: Menu, Home, Back
                                SizedBox(
                                  width: screenWidth,
                                  child: Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceEvenly,
                                    children: [
                                      _BottomBezelButton(
                                        icon: Icons.menu,
                                        label: 'Menu',
                                        tooltip:
                                            'Menu (${HardwareButton.menu.evKeyName})',
                                        isHome: false,
                                        onKeyChanged: (pressed) =>
                                            _sendKey(HardwareButton.menu, pressed),
                                      ),
                                      _BottomBezelButton(
                                        icon: Icons.home_outlined,
                                        label: 'Home',
                                        tooltip:
                                            'Home (${HardwareButton.home.evKeyName})',
                                        isHome: true,
                                        onKeyChanged: (pressed) =>
                                            _sendKey(HardwareButton.home, pressed),
                                      ),
                                      _BottomBezelButton(
                                        icon: Icons.arrow_back_ios_new,
                                        label: 'Back',
                                        tooltip:
                                            'Back (${HardwareButton.back.evKeyName})',
                                        isHome: false,
                                        onKeyChanged: (pressed) =>
                                            _sendKey(HardwareButton.back, pressed),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          // Right bezel edge: Power button
                          Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _SideEdgeButton(
                                label: 'PWR',
                                tooltip:
                                    'Power (${HardwareButton.power.evKeyName})',
                                icon: Icons.power_settings_new,
                                isLeft: false,
                                accentColor: const Color(0xFFEF4444),
                                onKeyChanged: (pressed) =>
                                    _sendKey(HardwareButton.power, pressed),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

class _TopControlBar extends StatelessWidget {
  const _TopControlBar({
    required this.state,
    required this.statusColor,
    required this.pulseAnimation,
    required this.canStart,
    required this.canStop,
    required this.canRestart,
    required this.scaleFactor,
    required this.onStart,
    required this.onStop,
    required this.onRestart,
    required this.onScaleChanged,
  });

  final EmulatorState state;
  final Color statusColor;
  final Animation<double> pulseAnimation;
  final bool canStart;
  final bool canStop;
  final bool canRestart;
  final int scaleFactor;
  final VoidCallback onStart;
  final VoidCallback onStop;
  final VoidCallback onRestart;
  final ValueChanged<int> onScaleChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final showPulse =
        state == EmulatorState.starting || state == EmulatorState.booting;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: scheme.outlineVariant.withValues(alpha: 0.45),
        ),
      ),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        alignment: WrapAlignment.center,
        children: [
          FilledButton.tonalIcon(
            onPressed: canStart ? onStart : null,
            icon: const Icon(Icons.play_arrow, size: 18),
            label: const Text('Start'),
            style: FilledButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 12),
            ),
          ),
          OutlinedButton.icon(
            onPressed: canStop ? onStop : null,
            icon: const Icon(Icons.stop, size: 16),
            label: const Text('Stop'),
            style: OutlinedButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 10),
            ),
          ),
          IconButton.outlined(
            tooltip: 'Restart emulator',
            onPressed: canRestart ? onRestart : null,
            icon: const Icon(Icons.refresh, size: 18),
            visualDensity: VisualDensity.compact,
          ),
          // Animated status pill
          AnimatedContainer(
            duration: const Duration(milliseconds: 240),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: statusColor.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: statusColor.withValues(alpha: 0.45)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedBuilder(
                  animation: pulseAnimation,
                  builder: (context, _) {
                    final scale = showPulse
                        ? 0.8 + (pulseAnimation.value * 0.45)
                        : 1.0;
                    final opacity = showPulse
                        ? 0.45 + (pulseAnimation.value * 0.55)
                        : 1.0;
                    return Transform.scale(
                      scale: scale,
                      child: Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: statusColor.withValues(alpha: opacity),
                        ),
                      ),
                    );
                  },
                ),
                const SizedBox(width: 6),
                Text(
                  state.label,
                  style: TextStyle(
                    color: statusColor,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          // 2x / 3x viewport scale toggle
          SegmentedButton<int>(
            showSelectedIcon: false,
            style: ButtonStyle(
              visualDensity: VisualDensity.compact,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            segments: const [
              ButtonSegment<int>(value: 2, label: Text('2x')),
              ButtonSegment<int>(value: 3, label: Text('3x')),
            ],
            selected: <int>{scaleFactor},
            onSelectionChanged: (sel) => onScaleChanged(sel.first),
          ),
        ],
      ),
    );
  }
}

class _ViewportOverlay extends StatelessWidget {
  const _ViewportOverlay({
    required this.service,
    required this.statusColor,
    required this.scaleFactor,
    required this.isClamped,
  });

  final EmulatorProcessService service;
  final Color statusColor;
  final int scaleFactor;
  final bool isClamped;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final state = service.state;

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            scheme.primaryContainer.withValues(alpha: 0.22),
            scheme.surfaceContainerLowest,
            scheme.secondaryContainer.withValues(alpha: 0.16),
          ],
        ),
        borderRadius: BorderRadius.circular(5),
      ),
      padding: const EdgeInsets.all(14),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (state.isBusy)
            SizedBox(
              width: 28,
              height: 28,
              child: CircularProgressIndicator(
                strokeWidth: 2.5,
                color: statusColor,
              ),
            )
          else
            Icon(
              state == EmulatorState.running
                  ? Icons.monitor_heart_outlined
                  : Icons.smartphone_outlined,
              size: 32,
              color: statusColor,
            ),
          const SizedBox(height: 10),
          Text(
            'Ready for M2.2\nlive fb0 stream',
            textAlign: TextAlign.center,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w600,
              height: 1.25,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            service.statusDetail,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHigh.withValues(alpha: 0.72),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: scheme.outlineVariant.withValues(alpha: 0.4),
              ),
            ),
            child: Column(
              children: [
                Text(
                  '240×320 RGB565 • 120 dpi • ${scaleFactor}x'
                  '${isClamped ? ' (fit)' : ''}',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontFamily: 'Consolas',
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'ADB ${service.activeSerial}  •  QEMU :${service.consolePort}',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontFamily: 'Consolas',
                    color: scheme.primary,
                  ),
                ),
              ],
            ),
          ),
          if (service.lastKeyEventSummary != null) ...[
            const SizedBox(height: 10),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              child: Container(
                key: ValueKey<String>(service.lastKeyEventSummary!),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: scheme.primary.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  service.lastKeyEventSummary!,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontFamily: 'Consolas',
                    color: scheme.onSurface,
                  ),
                ),
              ),
            ),
          ],
          if (service.lastError != null) ...[
            const SizedBox(height: 8),
            Text(
              service.lastError!,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                color: scheme.error,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _TactileHardwareButton extends StatefulWidget {
  const _TactileHardwareButton({
    required this.tooltip,
    required this.onKeyChanged,
    required this.borderRadius,
    required this.child,
  });

  final String tooltip;
  final ValueChanged<bool> onKeyChanged;
  final BorderRadius borderRadius;
  final Widget child;

  @override
  State<_TactileHardwareButton> createState() => _TactileHardwareButtonState();
}

class _TactileHardwareButtonState extends State<_TactileHardwareButton> {
  bool _pressed = false;

  void _setPressed(bool next) {
    if (_pressed == next) return;
    setState(() => _pressed = next);
    widget.onKeyChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: widget.tooltip,
      child: AnimatedScale(
        scale: _pressed ? 0.91 : 1.0,
        duration: const Duration(milliseconds: 90),
        curve: Curves.easeOutCubic,
        child: Material(
          color: Colors.transparent,
          borderRadius: widget.borderRadius,
          child: InkWell(
            borderRadius: widget.borderRadius,
            onTapDown: (_) => _setPressed(true),
            onTapUp: (_) => _setPressed(false),
            onTapCancel: () => _setPressed(false),
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

class _SideEdgeButton extends StatelessWidget {
  const _SideEdgeButton({
    required this.label,
    required this.tooltip,
    required this.icon,
    required this.isLeft,
    required this.onKeyChanged,
    this.accentColor,
  });

  final String label;
  final String tooltip;
  final IconData icon;
  final bool isLeft;
  final ValueChanged<bool> onKeyChanged;
  final Color? accentColor;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final radius = isLeft
        ? const BorderRadius.horizontal(left: Radius.circular(10))
        : const BorderRadius.horizontal(right: Radius.circular(10));
    final fg = accentColor ?? scheme.onSurfaceVariant;

    return _TactileHardwareButton(
      tooltip: tooltip,
      onKeyChanged: onKeyChanged,
      borderRadius: radius,
      child: Container(
        width: 34,
        height: 68,
        decoration: BoxDecoration(
          color: const Color(0xFF222229),
          borderRadius: radius,
          border: Border.all(
            color: (accentColor ?? scheme.outlineVariant).withValues(alpha: 0.45),
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 15, color: fg),
            const SizedBox(height: 3),
            Text(
              label,
              style: TextStyle(
                fontSize: 8.5,
                fontWeight: FontWeight.w700,
                color: fg,
                letterSpacing: 0.3,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BottomBezelButton extends StatelessWidget {
  const _BottomBezelButton({
    required this.icon,
    required this.label,
    required this.tooltip,
    required this.isHome,
    required this.onKeyChanged,
  });

  final IconData icon;
  final String label;
  final String tooltip;
  final bool isHome;
  final ValueChanged<bool> onKeyChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final radius = BorderRadius.circular(isHome ? 16 : 12);

    return _TactileHardwareButton(
      tooltip: tooltip,
      onKeyChanged: onKeyChanged,
      borderRadius: radius,
      child: Container(
        width: isHome ? 68 : 48,
        height: 34,
        decoration: BoxDecoration(
          color: isHome ? const Color(0xFF262630) : const Color(0xFF1C1C23),
          borderRadius: radius,
          border: Border.all(
            color: isHome
                ? scheme.primary.withValues(alpha: 0.55)
                : Colors.white24,
            width: isHome ? 1.4 : 1.0,
          ),
        ),
        child: Icon(
          icon,
          size: isHome ? 18 : 15,
          color: isHome ? Colors.white : Colors.white70,
        ),
      ),
    );
  }
}
