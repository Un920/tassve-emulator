import 'dart:async';
import 'dart:math' as math;
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../services/emulator_process_service.dart';
import '../../services/qemu_console_client.dart';
import '../../services/screen_stream_service.dart';
import '../../services/screenshot_service.dart';
import '../../services/slot_service.dart';

/// Viewport scaling modes for the 240×320 LDPI display.
enum ViewportScaleMode {
  x1('1x', 1),
  x2('2x', 2),
  x3('3x', 3),
  fit('Fit', null);

  const ViewportScaleMode(this.label, this.requestedMultiplier);

  final String label;
  final int? requestedMultiplier;
}

/// Texture sampling mode for the live VNC display surface.
enum ViewportFilterMode {
  sharp('Sharp'),
  smooth('Smooth');

  const ViewportFilterMode(this.label);

  final String label;
}

/// Computed logical viewport size aligned to whole physical pixels.
class ViewportScaleResult {
  const ViewportScaleResult({
    required this.logicalSize,
    required this.physicalMultiplier,
    required this.isClamped,
  });

  final Size logicalSize;
  final int? physicalMultiplier;
  final bool isClamped;
}

/// Pure DPR-aware integer physical-pixel scaling calculator for 240×320.
class ViewportScaleCalculator {
  const ViewportScaleCalculator._();

  static ViewportScaleResult compute({
    required ViewportScaleMode mode,
    required double maxLogicalWidth,
    required double maxLogicalHeight,
    required double devicePixelRatio,
    int nativeWidth = QemuConsoleProtocol.screenWidth,
    int nativeHeight = QemuConsoleProtocol.screenHeight,
  }) {
    final dpr = devicePixelRatio > 0 ? devicePixelRatio : 1.0;
    final maxPhysW = math.max(1, (maxLogicalWidth * dpr).floor());
    final maxPhysH = math.max(1, (maxLogicalHeight * dpr).floor());

    if (mode == ViewportScaleMode.fit ||
        maxPhysW < nativeWidth ||
        maxPhysH < nativeHeight) {
      final scale = math.min(maxPhysW / nativeWidth, maxPhysH / nativeHeight);
      final fitPhysW = math.max(1, (nativeWidth * scale).floor());
      final fitPhysH = math.max(1, (nativeHeight * scale).floor());
      return ViewportScaleResult(
        logicalSize: Size(fitPhysW / dpr, fitPhysH / dpr),
        physicalMultiplier: null,
        isClamped: mode != ViewportScaleMode.fit,
      );
    }

    final requested = mode.requestedMultiplier!;
    final maxIntMult = math.max(
      1,
      math.min(maxPhysW ~/ nativeWidth, maxPhysH ~/ nativeHeight),
    );
    final mult = math.min(requested, maxIntMult);
    return ViewportScaleResult(
      logicalSize: Size((mult * nativeWidth) / dpr, (mult * nativeHeight) / dpr),
      physicalMultiplier: mult,
      isClamped: mult < requested,
    );
  }
}

/// Pure viewport-to-Android coordinate mapper (clamped to `0..239 x 0..319`).
class ViewportCoordinateMapper {
  const ViewportCoordinateMapper._();

  static math.Point<int> mapLocalToAndroid(
    Offset localPosition,
    Size viewportSize, {
    int screenWidth = QemuConsoleProtocol.screenWidth,
    int screenHeight = QemuConsoleProtocol.screenHeight,
  }) {
    if (viewportSize.width <= 0 || viewportSize.height <= 0) {
      return const math.Point<int>(0, 0);
    }
    final nx = (localPosition.dx / viewportSize.width).clamp(0.0, 1.0);
    final ny = (localPosition.dy / viewportSize.height).clamp(0.0, 1.0);
    final x = (nx * screenWidth).floor().clamp(0, screenWidth - 1);
    final y = (ny * screenHeight).floor().clamp(0, screenHeight - 1);
    return math.Point<int>(x, y);
  }
}

/// Captures a 1-click PNG screenshot and displays a Material 3 confirmation
/// SnackBar with an "Open Folder" action.
Future<void> captureAndNotifyScreenshot(
  BuildContext context,
  EmulatorProcessService service,
) async {
  try {
    final file = await service.captureScreenshot();
    if (!context.mounted) return;
    final name = file.path.split(Platform.pathSeparator).last;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('Saved $name'),
          action: SnackBarAction(
            label: 'Open Folder',
            onPressed: () {
              unawaited(
                ScreenshotService.openFolderInExplorer(
                  service.paths.screenshotsDir,
                ),
              );
            },
          ),
        ),
      );
  } catch (error) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('Screenshot failed: $error'),
        ),
      );
  }
}

/// Maps desktop keyboard keys to the 6 GT-S5570I hardware buttons.
HardwareButton? hardwareButtonForLogicalKey(LogicalKeyboardKey key) {
  if (key == LogicalKeyboardKey.escape) {
    return HardwareButton.back;
  }
  if (key == LogicalKeyboardKey.home) {
    return HardwareButton.home;
  }
  if (key == LogicalKeyboardKey.keyM) {
    return HardwareButton.menu;
  }
  if (key == LogicalKeyboardKey.keyP) {
    return HardwareButton.power;
  }
  if (key == LogicalKeyboardKey.arrowUp ||
      key == LogicalKeyboardKey.equal ||
      key == LogicalKeyboardKey.add ||
      key == LogicalKeyboardKey.numpadAdd) {
    return HardwareButton.volumeUp;
  }
  if (key == LogicalKeyboardKey.arrowDown ||
      key == LogicalKeyboardKey.minus ||
      key == LogicalKeyboardKey.numpadSubtract) {
    return HardwareButton.volumeDown;
  }
  return null;
}

/// Always-pinned left GT-S5570I device stage with lifecycle controls,
/// animated status pill, 2x/3x scale toggle, 6 tactile QEMU hardware keys,
/// desktop keyboard shortcuts, and a slim console status strip below the bezel.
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
  ViewportScaleMode _scaleMode = ViewportScaleMode.x2;
  ViewportFilterMode _filterMode = ViewportFilterMode.sharp;
  bool _capturingScreenshot = false;
  late final AnimationController _pulseController;
  final Set<HardwareButton> _activeKeyboardButtons = <HardwareButton>{};

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 950),
    )..repeat(reverse: true);
    HardwareKeyboard.instance.addHandler(_handleHardwareKey);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_handleHardwareKey);
    _pulseController.dispose();
    super.dispose();
  }

  bool _isTextInputFocused() {
    final focus = FocusManager.instance.primaryFocus;
    final context = focus?.context;
    if (context == null) {
      return false;
    }
    if (context.widget is EditableText) {
      return true;
    }
    return context.findAncestorWidgetOfExactType<EditableText>() != null;
  }

  bool _handleHardwareKey(KeyEvent event) {
    if (!mounted || _isTextInputFocused()) {
      return false;
    }
    final button = hardwareButtonForLogicalKey(event.logicalKey);
    if (button == null) {
      return false;
    }
    if (event is KeyDownEvent) {
      if (_activeKeyboardButtons.add(button)) {
        _sendKey(button, true);
      }
      return true;
    }
    if (event is KeyUpEvent) {
      if (_activeKeyboardButtons.remove(button)) {
        _sendKey(button, false);
      }
      return true;
    }
    return false;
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

  Future<void> _handleScreenshot() async {
    if (_capturingScreenshot) return;
    setState(() => _capturingScreenshot = true);
    try {
      await captureAndNotifyScreenshot(context, widget.emulatorService);
    } finally {
      if (mounted) {
        setState(() => _capturingScreenshot = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final merged = Listenable.merge(<Listenable>[
      widget.emulatorService,
      widget.emulatorService.slotService,
    ]);
    return ListenableBuilder(
      listenable: merged,
      builder: (context, _) {
        final service = widget.emulatorService;
        final slotService = service.slotService;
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
            final dpr = MediaQuery.of(context).devicePixelRatio;
            const chromeHeight = 232.0;
            const chromeWidth = 108.0;
            const borderWidth = 1.4;

            final maxScreenHeight =
                math.max(220.0, constraints.maxHeight - chromeHeight);
            final maxScreenWidth =
                math.max(165.0, constraints.maxWidth - chromeWidth);

            final scaleResult = ViewportScaleCalculator.compute(
              mode: _scaleMode,
              maxLogicalWidth: maxScreenWidth,
              maxLogicalHeight: maxScreenHeight,
              devicePixelRatio: dpr,
            );

            final screenWidth = scaleResult.logicalSize.width;
            final screenHeight = scaleResult.logicalSize.height;
            final isClamped = scaleResult.isClamped;

            return Container(
              color: scheme.surfaceContainerLowest,
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
              child: Column(
                children: [
                  _TopControlBar(
                    state: state,
                    statusColor: statusColor,
                    pulseAnimation: _pulseController,
                    canStart: canStart,
                    canStop: canStop,
                    canRestart: canRestart,
                    scaleMode: _scaleMode,
                    filterMode: _filterMode,
                    screenStream: service.screenStream,
                    capturingScreenshot: _capturingScreenshot,
                    slotService: slotService,
                    onSlotSelected: (slotId) async {
                      final res = await slotService.switchSlot(slotId);
                      if (!mounted || res.ok) return;
                      ScaffoldMessenger.of(this.context)
                        ..hideCurrentSnackBar()
                        ..showSnackBar(
                          SnackBar(
                            behavior: SnackBarBehavior.floating,
                            content: Text(res.message),
                          ),
                        );
                    },
                    onStart: () => unawaited(service.start()),
                    onStop: () => unawaited(service.stop()),
                    onRestart: () => unawaited(service.restart()),
                    onScreenshot: () => unawaited(_handleScreenshot()),
                    onScaleModeChanged: (mode) => setState(() {
                      _scaleMode = mode;
                    }),
                    onFilterModeChanged: (mode) => setState(() {
                      _filterMode = mode;
                    }),
                  ),
                  const SizedBox(height: 8),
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
                                tooltip: 'Volume Up '
                                    '(${HardwareButton.volumeUp.evKeyName}) '
                                    '[↑ / +]',
                                icon: Icons.volume_up,
                                isLeft: true,
                                onKeyChanged: (pressed) =>
                                    _sendKey(HardwareButton.volumeUp, pressed),
                              ),
                              const SizedBox(height: 6),
                              _SideEdgeButton(
                                label: 'VOL−',
                                tooltip: 'Volume Down '
                                    '(${HardwareButton.volumeDown.evKeyName}) '
                                    '[↓ / −]',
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
                            padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
                            decoration: BoxDecoration(
                              color: const Color(0xFF141418),
                              borderRadius: BorderRadius.circular(28),
                              border: Border.all(
                                color: scheme.primary.withValues(alpha: 0.42),
                                width: 1.5,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: scheme.primary.withValues(alpha: 0.14),
                                  blurRadius: 20,
                                  spreadRadius: 1,
                                ),
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.34),
                                  blurRadius: 22,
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
                                      width: 40,
                                      height: 4,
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
                                const SizedBox(height: 8),
                                // Exact inner pixel size (border sits outside viewport pixels)
                                AnimatedContainer(
                                  duration: const Duration(milliseconds: 280),
                                  curve: Curves.easeOutCubic,
                                  width: screenWidth + (borderWidth * 2),
                                  height: screenHeight + (borderWidth * 2),
                                  decoration: BoxDecoration(
                                    color: scheme.surfaceContainerHighest
                                        .withValues(alpha: 0.25),
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(
                                      color:
                                          scheme.primary.withValues(alpha: 0.78),
                                      width: borderWidth,
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: scheme.primary
                                            .withValues(alpha: 0.24),
                                        blurRadius: 10,
                                      ),
                                    ],
                                  ),
                                  child: SizedBox(
                                    width: screenWidth,
                                    height: screenHeight,
                                    child: _InteractivePhoneViewport(
                                      service: service,
                                      statusColor: statusColor,
                                      scaleMode: _scaleMode,
                                      filterMode: _filterMode,
                                      physicalMultiplier:
                                          scaleResult.physicalMultiplier,
                                      isClamped: isClamped,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 8),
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
                                        tooltip: 'Menu '
                                            '(${HardwareButton.menu.evKeyName}) '
                                            '[M]',
                                        isHome: false,
                                        onKeyChanged: (pressed) =>
                                            _sendKey(HardwareButton.menu, pressed),
                                      ),
                                      _BottomBezelButton(
                                        icon: Icons.home_outlined,
                                        label: 'Home',
                                        tooltip: 'Home '
                                            '(${HardwareButton.home.evKeyName}) '
                                            '[Home]',
                                        isHome: true,
                                        onKeyChanged: (pressed) =>
                                            _sendKey(HardwareButton.home, pressed),
                                      ),
                                      _BottomBezelButton(
                                        icon: Icons.arrow_back_ios_new,
                                        label: 'Back',
                                        tooltip: 'Back '
                                            '(${HardwareButton.back.evKeyName}) '
                                            '[Esc]',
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
                                tooltip: 'Power '
                                    '(${HardwareButton.power.evKeyName}) [P]',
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
                  const SizedBox(height: 8),
                  // Slim dedicated status strip underneath bezel (keeps fb0 viewport clean)
                  _ConsoleStatusStrip(service: service),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

class _ConsoleStatusStrip extends StatelessWidget {
  const _ConsoleStatusStrip({required this.service});

  final EmulatorProcessService service;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final merged = Listenable.merge(<Listenable>[service, service.screenStream]);

    return ListenableBuilder(
      listenable: merged,
      builder: (context, _) {
        final stream = service.screenStream;
        final streamStatus = stream.status;
        final metrics = stream.metrics;
        final hasError = service.lastError != null;
        final isStreaming = streamStatus == ScreenStreamStatus.streaming;
        final isConnecting = streamStatus == ScreenStreamStatus.connecting ||
            streamStatus == ScreenStreamStatus.reconnecting;

        final text = hasError
            ? service.lastError!
            : (service.lastKeyEventSummary ??
                'Keys: Esc Back • Home • M Menu • P Power • ↑/↓ Vol');
        final isEvent = !hasError && service.lastKeyEventSummary != null;

        final streamLabel = isStreaming
            ? 'Live (${stream.transportLabel}) • '
                '${metrics.width}×${metrics.height} • '
                '${metrics.fps.toStringAsFixed(1)} fps'
            : (isConnecting
                ? '${streamStatus.label} (${stream.transportLabel})…'
                : null);
        final streamColor = isStreaming
            ? const Color(0xFF10B981)
            : const Color(0xFFF59E0B);

        return Container(
          width: double.infinity,
          constraints: const BoxConstraints(minHeight: 28),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: hasError
                ? scheme.errorContainer.withValues(alpha: 0.45)
                : (isEvent
                    ? scheme.primary.withValues(alpha: 0.14)
                    : scheme.surfaceContainerLow),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: hasError
                  ? scheme.error.withValues(alpha: 0.5)
                  : scheme.primary.withValues(alpha: isEvent ? 0.42 : 0.2),
            ),
          ),
          child: Row(
            children: [
              if (streamLabel != null) ...[
                Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: streamColor,
                  ),
                ),
                const SizedBox(width: 5),
                Text(
                  streamLabel,
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontFamily: 'Consolas',
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: streamColor,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 7),
                  child: Text(
                    '|',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.outlineVariant,
                    ),
                  ),
                ),
              ],
              Icon(
                hasError
                    ? Icons.error_outline
                    : (isEvent ? Icons.bolt : Icons.keyboard_outlined),
                size: 14,
                color: hasError ? scheme.error : scheme.primary,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 160),
                  child: Text(
                    text,
                    key: ValueKey<String>(text),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontFamily: 'Consolas',
                      fontSize: 10.5,
                      color: hasError ? scheme.error : scheme.onSurface,
                    ),
                  ),
                ),
              ),
            ],
          ),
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
    required this.scaleMode,
    required this.filterMode,
    required this.screenStream,
    required this.capturingScreenshot,
    required this.slotService,
    required this.onSlotSelected,
    required this.onStart,
    required this.onStop,
    required this.onRestart,
    required this.onScreenshot,
    required this.onScaleModeChanged,
    required this.onFilterModeChanged,
  });

  final EmulatorState state;
  final Color statusColor;
  final Animation<double> pulseAnimation;
  final bool canStart;
  final bool canStop;
  final bool canRestart;
  final ViewportScaleMode scaleMode;
  final ViewportFilterMode filterMode;
  final ScreenStreamSource screenStream;
  final bool capturingScreenshot;
  final SlotService slotService;
  final Future<void> Function(String slotId) onSlotSelected;
  final VoidCallback onStart;
  final VoidCallback onStop;
  final VoidCallback onRestart;
  final VoidCallback onScreenshot;
  final ValueChanged<ViewportScaleMode> onScaleModeChanged;
  final ValueChanged<ViewportFilterMode> onFilterModeChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final showPulse =
        state == EmulatorState.starting || state == EmulatorState.booting;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: scheme.primary.withValues(alpha: 0.25),
        ),
      ),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        alignment: WrapAlignment.center,
        children: [
          FilledButton.icon(
            onPressed: canStart ? onStart : null,
            icon: const Icon(Icons.play_arrow, size: 17),
            label: const Text('Start'),
            style: FilledButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 11),
            ),
          ),
          OutlinedButton.icon(
            onPressed: canStop ? onStop : null,
            icon: const Icon(Icons.stop, size: 15),
            label: const Text('Stop'),
            style: OutlinedButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 10),
            ),
          ),
          IconButton.outlined(
            tooltip: 'Restart emulator',
            onPressed: canRestart ? onRestart : null,
            icon: const Icon(Icons.refresh, size: 17),
            visualDensity: VisualDensity.compact,
          ),
          ListenableBuilder(
            listenable: screenStream,
            builder: (context, _) {
              final hasFrame = screenStream.currentFrame != null;
              return IconButton.outlined(
                tooltip: hasFrame
                    ? 'Capture PNG screenshot'
                    : 'Screenshot (requires live stream)',
                onPressed: hasFrame && !capturingScreenshot
                    ? onScreenshot
                    : null,
                icon: const Icon(Icons.camera_alt_outlined, size: 17),
                visualDensity: VisualDensity.compact,
              );
            },
          ),
          // Animated status pill (green strictly on Running)
          AnimatedContainer(
            duration: const Duration(milliseconds: 240),
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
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
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: statusColor.withValues(alpha: opacity),
                        ),
                      ),
                    );
                  },
                ),
                const SizedBox(width: 5),
                Text(
                  state.label,
                  style: TextStyle(
                    color: statusColor,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          _RomSlotChip(
            slotService: slotService,
            isLocked: state != EmulatorState.stopped,
            onSlotSelected: onSlotSelected,
          ),
          // DPR-aware integer scale toggle (1x / 2x / 3x / Fit)
          SegmentedButton<ViewportScaleMode>(
            showSelectedIcon: false,
            style: const ButtonStyle(
              visualDensity: VisualDensity.compact,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              padding: WidgetStatePropertyAll<EdgeInsets>(
                EdgeInsets.symmetric(horizontal: 8),
              ),
            ),
            segments: const [
              ButtonSegment<ViewportScaleMode>(
                value: ViewportScaleMode.x1,
                label: Text('1x'),
              ),
              ButtonSegment<ViewportScaleMode>(
                value: ViewportScaleMode.x2,
                label: Text('2x'),
              ),
              ButtonSegment<ViewportScaleMode>(
                value: ViewportScaleMode.x3,
                label: Text('3x'),
              ),
              ButtonSegment<ViewportScaleMode>(
                value: ViewportScaleMode.fit,
                label: Text('Fit'),
              ),
            ],
            selected: <ViewportScaleMode>{scaleMode},
            onSelectionChanged: (sel) => onScaleModeChanged(sel.first),
          ),
          // Nearest-neighbor vs smooth filter toggle
          SegmentedButton<ViewportFilterMode>(
            showSelectedIcon: false,
            style: const ButtonStyle(
              visualDensity: VisualDensity.compact,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              padding: WidgetStatePropertyAll<EdgeInsets>(
                EdgeInsets.symmetric(horizontal: 8),
              ),
            ),
            segments: const [
              ButtonSegment<ViewportFilterMode>(
                value: ViewportFilterMode.sharp,
                label: Text('Sharp'),
              ),
              ButtonSegment<ViewportFilterMode>(
                value: ViewportFilterMode.smooth,
                label: Text('Smooth'),
              ),
            ],
            selected: <ViewportFilterMode>{filterMode},
            onSelectionChanged: (sel) => onFilterModeChanged(sel.first),
          ),
        ],
      ),
    );
  }
}

class _InteractivePhoneViewport extends StatefulWidget {
  const _InteractivePhoneViewport({
    required this.service,
    required this.statusColor,
    required this.scaleMode,
    required this.filterMode,
    required this.physicalMultiplier,
    required this.isClamped,
  });

  final EmulatorProcessService service;
  final Color statusColor;
  final ViewportScaleMode scaleMode;
  final ViewportFilterMode filterMode;
  final int? physicalMultiplier;
  final bool isClamped;

  @override
  State<_InteractivePhoneViewport> createState() =>
      _InteractivePhoneViewportState();
}

class _InteractivePhoneViewportState extends State<_InteractivePhoneViewport> {
  static const int _moveThrottleMs = 25;
  static const int _moveMinDeltaPx = 2;

  int? _activePointerId;
  Offset? _touchIndicatorPos;
  int _lastSentX = -1;
  int _lastSentY = -1;
  DateTime _lastMoveSentAt = DateTime.fromMillisecondsSinceEpoch(0);

  Offset _clampLocal(Offset pos, Size size) {
    return Offset(
      pos.dx.clamp(0.0, math.max(0.0, size.width)),
      pos.dy.clamp(0.0, math.max(0.0, size.height)),
    );
  }

  void _onPointerDown(PointerDownEvent event, Size viewportSize) {
    if (event.buttons != 0 && (event.buttons & kPrimaryButton) == 0) {
      return;
    }
    if (_activePointerId != null) {
      return;
    }
    final local = _clampLocal(event.localPosition, viewportSize);
    final pt = ViewportCoordinateMapper.mapLocalToAndroid(local, viewportSize);
    _activePointerId = event.pointer;
    _lastSentX = pt.x;
    _lastSentY = pt.y;
    _lastMoveSentAt = DateTime.now();
    setState(() => _touchIndicatorPos = local);
    unawaited(widget.service.sendTouchDown(pt.x, pt.y));
  }

  void _onPointerMove(PointerMoveEvent event, Size viewportSize) {
    if (event.pointer != _activePointerId) {
      return;
    }
    final local = _clampLocal(event.localPosition, viewportSize);
    setState(() => _touchIndicatorPos = local);

    final pt = ViewportCoordinateMapper.mapLocalToAndroid(local, viewportSize);
    final now = DateTime.now();
    final elapsedMs = now.difference(_lastMoveSentAt).inMilliseconds;
    final movedPx = (pt.x - _lastSentX).abs() >= _moveMinDeltaPx ||
        (pt.y - _lastSentY).abs() >= _moveMinDeltaPx;

    if (elapsedMs >= _moveThrottleMs && movedPx) {
      _lastSentX = pt.x;
      _lastSentY = pt.y;
      _lastMoveSentAt = now;
      unawaited(widget.service.sendTouchMove(pt.x, pt.y));
    }
  }

  void _onPointerEnd(PointerEvent event, Size viewportSize) {
    if (event.pointer != _activePointerId) {
      return;
    }
    final local = _clampLocal(event.localPosition, viewportSize);
    final pt = ViewportCoordinateMapper.mapLocalToAndroid(local, viewportSize);
    _activePointerId = null;
    _lastSentX = -1;
    _lastSentY = -1;
    setState(() => _touchIndicatorPos = null);
    unawaited(widget.service.sendTouchUp(pt.x, pt.y));
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final stream = widget.service.screenStream;

    return ListenableBuilder(
      listenable: stream,
      builder: (context, _) {
        final frame = stream.currentFrame;

        return ClipRRect(
          borderRadius: BorderRadius.circular(4.6),
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 280),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            child: frame != null
                ? LayoutBuilder(
                    key: const ValueKey<String>('live_surface'),
                    builder: (context, constraints) {
                      final viewportSize = Size(
                        constraints.maxWidth,
                        constraints.maxHeight,
                      );
                      return MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: Listener(
                          behavior: HitTestBehavior.opaque,
                          onPointerDown: (e) => _onPointerDown(e, viewportSize),
                          onPointerMove: (e) => _onPointerMove(e, viewportSize),
                          onPointerUp: (e) => _onPointerEnd(e, viewportSize),
                          onPointerCancel: (e) =>
                              _onPointerEnd(e, viewportSize),
                          child: CustomPaint(
                            size: viewportSize,
                            painter: _LiveScreenPainter(
                              image: frame,
                              touchPosition: _touchIndicatorPos,
                              accentColor: scheme.primary,
                              filterMode: widget.filterMode,
                            ),
                          ),
                        ),
                      );
                    },
                  )
                : _ViewportPlaceholder(
                    key: const ValueKey<String>('placeholder'),
                    service: widget.service,
                    stream: stream,
                    statusColor: widget.statusColor,
                    scaleMode: widget.scaleMode,
                    physicalMultiplier: widget.physicalMultiplier,
                    isClamped: widget.isClamped,
                  ),
          ),
        );
      },
    );
  }
}

class _LiveScreenPainter extends CustomPainter {
  const _LiveScreenPainter({
    required this.image,
    required this.touchPosition,
    required this.accentColor,
    required this.filterMode,
  });

  final ui.Image image;
  final Offset? touchPosition;
  final Color accentColor;
  final ViewportFilterMode filterMode;

  @override
  void paint(Canvas canvas, Size size) {
    final srcRect = Rect.fromLTWH(
      0,
      0,
      image.width.toDouble(),
      image.height.toDouble(),
    );
    final dstRect = Offset.zero & size;
    final isSharp = filterMode == ViewportFilterMode.sharp;
    final paint = Paint()
      ..filterQuality = isSharp ? FilterQuality.none : FilterQuality.medium
      ..isAntiAlias = !isSharp;
    canvas.drawImageRect(image, srcRect, dstRect, paint);

    final touch = touchPosition;
    if (touch != null) {
      final fillPaint = Paint()
        ..color = accentColor.withValues(alpha: 0.35)
        ..style = PaintingStyle.fill;
      final ringPaint = Paint()
        ..color = accentColor.withValues(alpha: 0.85)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8;
      canvas.drawCircle(touch, 6, fillPaint);
      canvas.drawCircle(touch, 11, ringPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _LiveScreenPainter oldDelegate) {
    return !identical(oldDelegate.image, image) ||
        oldDelegate.touchPosition != touchPosition ||
        oldDelegate.accentColor != accentColor ||
        oldDelegate.filterMode != filterMode;
  }
}

class _ViewportPlaceholder extends StatelessWidget {
  const _ViewportPlaceholder({
    super.key,
    required this.service,
    required this.stream,
    required this.statusColor,
    required this.scaleMode,
    required this.physicalMultiplier,
    required this.isClamped,
  });

  final EmulatorProcessService service;
  final ScreenStreamSource stream;
  final Color statusColor;
  final ViewportScaleMode scaleMode;
  final int? physicalMultiplier;
  final bool isClamped;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final state = service.state;
    final isConnecting = stream.status == ScreenStreamStatus.connecting ||
        stream.status == ScreenStreamStatus.reconnecting;
    final headline = state == EmulatorState.running && isConnecting
        ? 'Connecting to live\n${stream.transportLabel} stream...'
        : '240×320 LDPI Display\n(${state.label})';

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            scheme.primary.withValues(alpha: 0.14),
            scheme.surfaceContainerLowest,
            scheme.primaryContainer.withValues(alpha: 0.18),
          ],
        ),
        borderRadius: BorderRadius.circular(5),
      ),
      padding: const EdgeInsets.all(14),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (state.isBusy || isConnecting)
            SizedBox(
              width: 26,
              height: 26,
              child: CircularProgressIndicator(
                strokeWidth: 2.5,
                color: scheme.primary,
              ),
            )
          else
            Icon(
              state == EmulatorState.running
                  ? Icons.monitor_heart_outlined
                  : Icons.smartphone_outlined,
              size: 30,
              color: scheme.primary,
            ),
          const SizedBox(height: 10),
          Text(
            headline,
            textAlign: TextAlign.center,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w600,
              height: 1.25,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            stream.lastError ?? service.statusDetail,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHigh.withValues(alpha: 0.72),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: scheme.primary.withValues(alpha: 0.3),
              ),
            ),
            child: Column(
              children: [
                Text(
                  '240×320 RGB565 • 120 dpi • '
                  '${physicalMultiplier != null ? '${physicalMultiplier}x' : scaleMode.label}'
                  '${isClamped ? ' (fit)' : ''}',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontFamily: 'Consolas',
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'VNC :${service.vncPort} • QEMU :${service.consolePort}',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontFamily: 'Consolas',
                    color: scheme.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  service.slotService.activeSlot.androidApiBadge,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontFamily: 'Consolas',
                    fontSize: 10,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RomSlotChip extends StatelessWidget {
  const _RomSlotChip({
    required this.slotService,
    required this.isLocked,
    required this.onSlotSelected,
  });

  final SlotService slotService;
  final bool isLocked;
  final Future<void> Function(String slotId) onSlotSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final active = slotService.activeSlot;

    final chipBody = AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: isLocked
            ? scheme.surfaceContainerHighest.withValues(alpha: 0.5)
            : scheme.primary.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isLocked
              ? scheme.outlineVariant.withValues(alpha: 0.45)
              : scheme.primary.withValues(alpha: 0.45),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isLocked ? Icons.lock_outline : Icons.layers_outlined,
            size: 13.5,
            color: isLocked ? scheme.onSurfaceVariant : scheme.primary,
          ),
          const SizedBox(width: 4),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 180),
            child: Text(
              active.shortBadge,
              key: ValueKey<String>(active.id),
              style: TextStyle(
                color: isLocked ? scheme.onSurfaceVariant : scheme.primary,
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          if (!isLocked) ...[
            const SizedBox(width: 2),
            Icon(
              Icons.arrow_drop_down,
              size: 15,
              color: scheme.primary,
            ),
          ],
        ],
      ),
    );

    if (isLocked) {
      return Tooltip(
        message: 'Stop emulator to switch ROM slots',
        child: chipBody,
      );
    }

    return PopupMenuButton<String>(
      tooltip: 'Switch ROM slot (${active.name})',
      onSelected: (slotId) => unawaited(onSlotSelected(slotId)),
      itemBuilder: (context) {
        return slotService.slots.map((slot) {
          final isCurrent = slot.id == active.id;
          return PopupMenuItem<String>(
            value: slot.id,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  isCurrent ? Icons.check_circle : Icons.radio_button_unchecked,
                  size: 16,
                  color: isCurrent ? scheme.primary : scheme.onSurfaceVariant,
                ),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      slot.name,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      '${slot.androidApiBadge} • ${slot.targetRom}',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                        fontSize: 10.5,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          );
        }).toList();
      },
      child: chipBody,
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
    final fg = accentColor ?? scheme.primary;

    return _TactileHardwareButton(
      tooltip: tooltip,
      onKeyChanged: onKeyChanged,
      borderRadius: radius,
      child: Container(
        width: 34,
        height: 64,
        decoration: BoxDecoration(
          color: const Color(0xFF222229),
          borderRadius: radius,
          border: Border.all(
            color: (accentColor ?? scheme.primary).withValues(alpha: 0.45),
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 15, color: fg),
            const SizedBox(height: 2),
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
        width: isHome ? 64 : 46,
        height: 32,
        decoration: BoxDecoration(
          color: isHome ? const Color(0xFF262630) : const Color(0xFF1C1C23),
          borderRadius: radius,
          border: Border.all(
            color: isHome
                ? scheme.primary.withValues(alpha: 0.85)
                : scheme.primary.withValues(alpha: 0.32),
            width: isHome ? 1.5 : 1.0,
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
