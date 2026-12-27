import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../services/emulator_process_service.dart';
import '../../services/qemu_console_client.dart';
import '../../services/screen_stream_service.dart';
import '../../services/screenshot_service.dart';
import '../../services/slot_service.dart';
import '../../theme/theme_controller.dart';

/// Computed logical viewport size fitting strictly inside the available stage
/// bounds at an exact 3:4 (`240:320`) aspect ratio, aligned to physical pixels.
class ViewportScaleResult {
  const ViewportScaleResult({
    required this.logicalSize,
    required this.physicalSize,
    required this.scaleFactor,
  });

  final Size logicalSize;
  final Size physicalSize;
  final double scaleFactor;
}

/// Pure DPR-aware 3:4 Fit scaling calculator for the 240×320 LDPI display.
class ViewportScaleCalculator {
  const ViewportScaleCalculator._();

  static ViewportScaleResult computeFit({
    required double maxLogicalWidth,
    required double maxLogicalHeight,
    required double devicePixelRatio,
    int nativeWidth = QemuConsoleProtocol.screenWidth,
    int nativeHeight = QemuConsoleProtocol.screenHeight,
  }) {
    final dpr = devicePixelRatio > 0 ? devicePixelRatio : 1.0;
    final safeMaxW = math.max(1.0, maxLogicalWidth);
    final safeMaxH = math.max(1.0, maxLogicalHeight);
    final maxPhysW = math.max(1, (safeMaxW * dpr).floor());
    final maxPhysH = math.max(1, (safeMaxH * dpr).floor());

    // Exact 3:4 ratio fit derived from the limiting dimension so there are
    // zero side pillars and zero vertical/horizontal overflow.
    final aspect = nativeWidth / nativeHeight;
    double physW = maxPhysH * aspect;
    double physH = maxPhysH.toDouble();
    if (physW > maxPhysW) {
      physW = maxPhysW.toDouble();
      physH = maxPhysW / aspect;
    }

    final snappedPhysW = math.max(1, physW.floor());
    final snappedPhysH = math.max(1, physH.floor());
    return ViewportScaleResult(
      logicalSize: Size(snappedPhysW / dpr, snappedPhysH / dpr),
      physicalSize: Size(snappedPhysW.toDouble(), snappedPhysH.toDouble()),
      scaleFactor: snappedPhysW / nativeWidth,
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

/// Default auto-dismiss duration for screenshot confirmation SnackBars.
const Duration kScreenshotSnackBarDuration = Duration(milliseconds: 3800);

/// Builds a theme-matched floating SnackBar that ALWAYS auto-dismisses even
/// when an action button is attached (`persist: false` overrides M3 default).
SnackBar buildScreenshotSavedSnackBar({
  required BuildContext context,
  required String filename,
  required VoidCallback onOpenFolder,
}) {
  final theme = Theme.of(context);
  final scheme = theme.colorScheme;

  return SnackBar(
    persist: false,
    duration: kScreenshotSnackBarDuration,
    behavior: SnackBarBehavior.floating,
    backgroundColor: scheme.surfaceContainerHigh,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(14),
      side: BorderSide(color: scheme.primary.withValues(alpha: 0.45)),
    ),
    content: Row(
      children: [
        Icon(Icons.check_circle_outline, size: 18, color: scheme.primary),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            'Saved $filename',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: scheme.onSurface,
              fontWeight: FontWeight.w600,
              fontSize: 12.5,
            ),
          ),
        ),
      ],
    ),
    action: SnackBarAction(
      label: 'Open Folder',
      textColor: scheme.primary,
      onPressed: onOpenFolder,
    ),
  );
}

/// Captures a 1-click PNG screenshot and displays a theme-matched auto-dismiss
/// confirmation SnackBar with an "Open Folder" action.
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
        buildScreenshotSavedSnackBar(
          context: context,
          filename: name,
          onOpenFolder: () {
            unawaited(
              ScreenshotService.openFolderInExplorer(
                service.paths.screenshotsDir,
              ),
            );
          },
        ),
      );
  } catch (error) {
    if (!context.mounted) return;
    final scheme = Theme.of(context).colorScheme;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          persist: false,
          duration: kScreenshotSnackBarDuration,
          behavior: SnackBarBehavior.floating,
          backgroundColor: scheme.errorContainer,
          content: Text(
            'Screenshot failed: $error',
            style: TextStyle(color: scheme.onErrorContainer),
          ),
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

/// Refined Material 3 pill-based display stage:
/// - Compact top pill toolbar (Start / Stop / Restart / Screenshot / ROM Slot)
/// - Floating exact 3:4 Fit 240×320 surface with animated accent glow backlight
/// - Bottom pill hardware button cluster with inline keyboard shortcut badges
class PhoneStage extends StatefulWidget {
  const PhoneStage({
    super.key,
    required this.emulatorService,
    required this.themeController,
  });

  final EmulatorProcessService emulatorService;
  final ThemeController themeController;

  @override
  State<PhoneStage> createState() => _PhoneStageState();
}

class _PhoneStageState extends State<PhoneStage>
    with SingleTickerProviderStateMixin {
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
    if (context == null) return false;
    if (context.widget is EditableText) return true;
    return context.findAncestorWidgetOfExactType<EditableText>() != null;
  }

  bool _handleHardwareKey(KeyEvent event) {
    if (!mounted || _isTextInputFocused()) return false;
    final button = hardwareButtonForLogicalKey(event.logicalKey);
    if (button == null) return false;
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
      widget.themeController,
    ]);

    return ListenableBuilder(
      listenable: merged,
      builder: (context, _) {
        final service = widget.emulatorService;
        final slotService = service.slotService;
        final themeCtrl = widget.themeController;
        final state = service.state;
        final scheme = Theme.of(context).colorScheme;
        final statusColor = _stateColor(context, state);

        final canStart =
            state == EmulatorState.stopped || state == EmulatorState.error;
        final canStop = state == EmulatorState.running ||
            state == EmulatorState.booting ||
            state == EmulatorState.starting;
        final canRestart = state == EmulatorState.running ||
            state == EmulatorState.booting;

        final glowEnabled = themeCtrl.backlightGlowEnabled;
        final glowStrength = glowEnabled ? themeCtrl.backlightGlowIntensity : 0.0;
        final animDuration = themeCtrl.scaleDuration(
          const Duration(milliseconds: 280),
        );

        return Container(
          color: scheme.surfaceContainerLowest,
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
          child: Column(
            children: [
              _TopControlBar(
                state: state,
                statusColor: statusColor,
                pulseAnimation: _pulseController,
                canStart: canStart,
                canStop: canStop,
                canRestart: canRestart,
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
                        persist: false,
                        duration: kScreenshotSnackBarDuration,
                        behavior: SnackBarBehavior.floating,
                        content: Text(res.message),
                      ),
                    );
                },
                onStart: () => unawaited(service.start()),
                onStop: () => unawaited(service.stop()),
                onRestart: () => unawaited(service.restart()),
                onScreenshot: () => unawaited(_handleScreenshot()),
              ),
              const SizedBox(height: 12),
              // Floating exact 3:4 Fit display area — measures actual remaining
              // space with zero hardcoded chromeHeight guesses.
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final dpr = MediaQuery.of(context).devicePixelRatio;
                    const glowMargin = 8.0;
                    final availW = math.max(
                      1.0,
                      constraints.maxWidth - (glowMargin * 2),
                    );
                    final availH = math.max(
                      1.0,
                      constraints.maxHeight - (glowMargin * 2),
                    );
                    final fit = ViewportScaleCalculator.computeFit(
                      maxLogicalWidth: availW,
                      maxLogicalHeight: availH,
                      devicePixelRatio: dpr,
                    );
                    final screenW = fit.logicalSize.width;
                    final screenH = fit.logicalSize.height;

                    return Center(
                      child: SizedBox(
                        width: screenW,
                        height: screenH,
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            // Ambient glowing backlight sits on its own
                            // RepaintBoundary layer behind the display surface
                            // so blurred BoxShadows are never re-rasterized on
                            // incoming VNC frames.
                            Positioned.fill(
                              child: RepaintBoundary(
                                child: AnimatedContainer(
                                  duration: animDuration,
                                  curve: Curves.easeOutCubic,
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(10),
                                    boxShadow: glowStrength > 0.01
                                        ? [
                                            BoxShadow(
                                              color: scheme.primary.withValues(
                                                alpha: 0.42 * glowStrength,
                                              ),
                                              blurRadius: 28 * glowStrength + 6,
                                              spreadRadius: 2 * glowStrength,
                                            ),
                                            BoxShadow(
                                              color: scheme.primary.withValues(
                                                alpha: 0.20 * glowStrength,
                                              ),
                                              blurRadius: 48 * glowStrength + 12,
                                              spreadRadius: 6 * glowStrength,
                                            ),
                                          ]
                                        : [
                                            BoxShadow(
                                              color: Colors.black
                                                  .withValues(alpha: 0.35),
                                              blurRadius: 16,
                                              offset: const Offset(0, 6),
                                            ),
                                          ],
                                  ),
                                ),
                              ),
                            ),
                            // Direct crisp display viewport (exact 3:4, zero pillars)
                            Positioned.fill(
                              child: _InteractivePhoneViewport(
                                service: service,
                                renderMode: themeCtrl.displayRenderMode,
                                accentColor: scheme.primary,
                              ),
                            ),
                            // Hairline accent border painted on top as IgnorePointer
                            // so border width never eats into or shifts display pixels.
                            Positioned.fill(
                              child: IgnorePointer(
                                child: AnimatedContainer(
                                  duration: animDuration,
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(
                                      color: scheme.primary.withValues(
                                        alpha: glowEnabled ? 0.65 : 0.35,
                                      ),
                                      width: 1.0,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 12),
              _HardwareButtonDock(
                onKeyChanged: _sendKey,
                motionDuration: themeCtrl.scaleDuration(
                  const Duration(milliseconds: 90),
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
    required this.screenStream,
    required this.capturingScreenshot,
    required this.slotService,
    required this.onSlotSelected,
    required this.onStart,
    required this.onStop,
    required this.onRestart,
    required this.onScreenshot,
  });

  final EmulatorState state;
  final Color statusColor;
  final Animation<double> pulseAnimation;
  final bool canStart;
  final bool canStop;
  final bool canRestart;
  final ScreenStreamSource screenStream;
  final bool capturingScreenshot;
  final SlotService slotService;
  final Future<void> Function(String slotId) onSlotSelected;
  final VoidCallback onStart;
  final VoidCallback onStop;
  final VoidCallback onRestart;
  final VoidCallback onScreenshot;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final showPulse =
        state == EmulatorState.starting || state == EmulatorState.booting;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: scheme.primary.withValues(alpha: 0.24),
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
            icon: const Icon(Icons.play_arrow, size: 16),
            label: const Text('Start'),
            style: FilledButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              shape: const StadiumBorder(),
            ),
          ),
          OutlinedButton.icon(
            onPressed: canStop ? onStop : null,
            icon: const Icon(Icons.stop, size: 15),
            label: const Text('Stop'),
            style: OutlinedButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 11),
              shape: const StadiumBorder(),
            ),
          ),
          IconButton.outlined(
            tooltip: 'Restart emulator',
            onPressed: canRestart ? onRestart : null,
            icon: const Icon(Icons.refresh, size: 17),
            visualDensity: VisualDensity.compact,
          ),
          ValueListenableBuilder<bool>(
            valueListenable: screenStream.hasFrameListenable,
            builder: (context, hasFrame, _) {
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
        ],
      ),
    );
  }
}

class _InteractivePhoneViewport extends StatefulWidget {
  const _InteractivePhoneViewport({
    required this.service,
    required this.renderMode,
    required this.accentColor,
  });

  final EmulatorProcessService service;
  final DisplayRenderMode renderMode;
  final Color accentColor;

  @override
  State<_InteractivePhoneViewport> createState() =>
      _InteractivePhoneViewportState();
}

class _InteractivePhoneViewportState extends State<_InteractivePhoneViewport> {
  static const int _moveThrottleMs = 25;
  static const int _moveMinDeltaPx = 2;

  int? _activePointerId;
  final ValueNotifier<Offset?> _touchIndicatorNotifier =
      ValueNotifier<Offset?>(null);
  int _lastSentX = -1;
  int _lastSentY = -1;
  DateTime _lastMoveSentAt = DateTime.fromMillisecondsSinceEpoch(0);

  @override
  void dispose() {
    _touchIndicatorNotifier.dispose();
    super.dispose();
  }

  Offset _clampLocal(Offset pos, Size size) {
    return Offset(
      pos.dx.clamp(0.0, math.max(0.0, size.width)),
      pos.dy.clamp(0.0, math.max(0.0, size.height)),
    );
  }

  void _onPointerDown(PointerDownEvent event, Size viewportSize) {
    if (event.buttons != 0 && (event.buttons & kPrimaryButton) == 0) return;
    if (_activePointerId != null) return;
    final local = _clampLocal(event.localPosition, viewportSize);
    final pt = ViewportCoordinateMapper.mapLocalToAndroid(local, viewportSize);
    _activePointerId = event.pointer;
    _lastSentX = pt.x;
    _lastSentY = pt.y;
    _lastMoveSentAt = DateTime.now();
    _touchIndicatorNotifier.value = local;
    unawaited(widget.service.sendTouchDown(pt.x, pt.y));
  }

  void _onPointerMove(PointerMoveEvent event, Size viewportSize) {
    if (event.pointer != _activePointerId) return;
    final local = _clampLocal(event.localPosition, viewportSize);
    _touchIndicatorNotifier.value = local;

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
    if (event.pointer != _activePointerId) return;
    final local = _clampLocal(event.localPosition, viewportSize);
    final pt = ViewportCoordinateMapper.mapLocalToAndroid(local, viewportSize);
    _activePointerId = null;
    _lastSentX = -1;
    _lastSentY = -1;
    _touchIndicatorNotifier.value = null;
    unawaited(widget.service.sendTouchUp(pt.x, pt.y));
  }

  @override
  Widget build(BuildContext context) {
    final stream = widget.service.screenStream;

    return ValueListenableBuilder<bool>(
      valueListenable: stream.hasFrameListenable,
      builder: (context, hasFrame, _) {
        // Avoid wrapping the live CustomPaint in ClipRRect or AnimatedSwitcher
        // Opacity saveLayers, which can force an intermediate bilinear pass on
        // desktop GPUs and blur FilterQuality.none LDPI pixels.
        if (hasFrame) {
          return LayoutBuilder(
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
                  onPointerCancel: (e) => _onPointerEnd(e, viewportSize),
                  child: RepaintBoundary(
                    child: CustomPaint(
                      size: viewportSize,
                      isComplex: true,
                      willChange: true,
                      painter: _LiveScreenPainter(
                        frameListenable: stream.frameListenable,
                        touchListenable: _touchIndicatorNotifier,
                        accentColor: widget.accentColor,
                        renderMode: widget.renderMode,
                      ),
                    ),
                  ),
                ),
              );
            },
          );
        }

        return ListenableBuilder(
          listenable: stream,
          builder: (context, _) => _ViewportPlaceholder(
            service: widget.service,
            stream: stream,
          ),
        );
      },
    );
  }
}

class _LiveScreenPainter extends CustomPainter {
  _LiveScreenPainter({
    required this.frameListenable,
    required this.touchListenable,
    required this.accentColor,
    required this.renderMode,
  })  : _imagePaint = Paint()
          ..filterQuality = renderMode.filterQuality
          ..isAntiAlias = renderMode != DisplayRenderMode.crisp,
        _touchFillPaint = Paint()
          ..color = accentColor.withValues(alpha: 0.35)
          ..style = PaintingStyle.fill,
        _touchRingPaint = Paint()
          ..color = accentColor.withValues(alpha: 0.85)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.8,
        super(
          repaint: Listenable.merge(<Listenable>[
            frameListenable,
            touchListenable,
          ]),
        );

  final ValueListenable<ui.Image?> frameListenable;
  final ValueListenable<Offset?> touchListenable;
  final Color accentColor;
  final DisplayRenderMode renderMode;
  final Paint _imagePaint;
  final Paint _touchFillPaint;
  final Paint _touchRingPaint;

  @override
  void paint(Canvas canvas, Size size) {
    final image = frameListenable.value;
    if (image == null) return;
    final srcRect = Rect.fromLTWH(
      0,
      0,
      image.width.toDouble(),
      image.height.toDouble(),
    );
    final dstRect = Offset.zero & size;
    canvas.drawImageRect(image, srcRect, dstRect, _imagePaint);

    final touch = touchListenable.value;
    if (touch != null) {
      canvas.drawCircle(touch, 6, _touchFillPaint);
      canvas.drawCircle(touch, 11, _touchRingPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _LiveScreenPainter oldDelegate) {
    return !identical(oldDelegate.frameListenable, frameListenable) ||
        !identical(oldDelegate.touchListenable, touchListenable) ||
        oldDelegate.accentColor != accentColor ||
        oldDelegate.renderMode != renderMode;
  }
}

/// Calm, minimal, uniformly dark idle placeholder (zero diagonal glint,
/// zero duplicate specs or info cards).
class _ViewportPlaceholder extends StatelessWidget {
  const _ViewportPlaceholder({
    required this.service,
    required this.stream,
  });

  final EmulatorProcessService service;
  final ScreenStreamSource stream;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final state = service.state;
    final isConnecting = stream.status == ScreenStreamStatus.connecting ||
        stream.status == ScreenStreamStatus.reconnecting;
    final isBusy = state.isBusy || isConnecting;

    final String label;
    if (state == EmulatorState.running && isConnecting) {
      label = 'Connecting…';
    } else if (state == EmulatorState.booting) {
      label = 'Booting…';
    } else if (state == EmulatorState.starting) {
      label = 'Starting…';
    } else if (state == EmulatorState.stopping) {
      label = 'Stopping…';
    } else {
      label = state.label;
    }

    return Container(
      decoration: BoxDecoration(
        color: theme.brightness == Brightness.dark
            ? const Color(0xFF0A0A0D)
            : scheme.surfaceContainer,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (isBusy)
              SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(
                  strokeWidth: 2.2,
                  color: scheme.primary,
                ),
              )
            else
              Icon(
                state == EmulatorState.error
                    ? Icons.error_outline
                    : Icons.power_settings_new_rounded,
                size: 28,
                color: state == EmulatorState.error
                    ? scheme.error
                    : scheme.onSurfaceVariant.withValues(alpha: 0.45),
              ),
            const SizedBox(height: 10),
            Text(
              label,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: state == EmulatorState.error
                    ? scheme.error
                    : scheme.onSurfaceVariant.withValues(alpha: 0.72),
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Non-overflowing ROM slot dropdown chip (fixes RenderFlex overflow #1).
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
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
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
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 130),
            child: Text(
              active.shortBadge,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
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
      constraints: const BoxConstraints(minWidth: 280, maxWidth: 380),
      position: PopupMenuPosition.under,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: scheme.primary.withValues(alpha: 0.3)),
      ),
      onSelected: (slotId) => unawaited(onSlotSelected(slotId)),
      itemBuilder: (context) {
        return slotService.slots.map((slot) {
          final isCurrent = slot.id == active.id;
          return PopupMenuItem<String>(
            value: slot.id,
            child: Row(
              children: [
                Icon(
                  isCurrent ? Icons.check_circle : Icons.radio_button_unchecked,
                  size: 16,
                  color: isCurrent ? scheme.primary : scheme.onSurfaceVariant,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        slot.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        '${slot.androidApiBadge} • ${slot.targetRom}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                          fontSize: 10.5,
                        ),
                      ),
                    ],
                  ),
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

/// Refined Material 3 pill-shaped hardware button dock below the display,
/// with each button's keyboard shortcut embedded as a subtle keycap badge.
class _HardwareButtonDock extends StatelessWidget {
  const _HardwareButtonDock({
    required this.onKeyChanged,
    required this.motionDuration,
  });

  final void Function(HardwareButton button, bool pressed) onKeyChanged;
  final Duration motionDuration;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(26),
        border: Border.all(
          color: scheme.primary.withValues(alpha: 0.22),
        ),
      ),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          _PillHardwareButton(
            icon: Icons.layers_outlined,
            label: 'Recents',
            keycap: 'M',
            tooltip: 'Recents / Menu (${HardwareButton.menu.evKeyName}) [M]',
            duration: motionDuration,
            onKeyChanged: (p) => onKeyChanged(HardwareButton.menu, p),
          ),
          _PillHardwareButton(
            icon: Icons.home_outlined,
            label: 'Home',
            keycap: 'Home',
            isEmphasized: true,
            tooltip: 'Home (${HardwareButton.home.evKeyName}) [Home]',
            duration: motionDuration,
            onKeyChanged: (p) => onKeyChanged(HardwareButton.home, p),
          ),
          _PillHardwareButton(
            icon: Icons.arrow_back_ios_new,
            label: 'Back',
            keycap: 'Esc',
            tooltip: 'Back (${HardwareButton.back.evKeyName}) [Esc]',
            duration: motionDuration,
            onKeyChanged: (p) => onKeyChanged(HardwareButton.back, p),
          ),
          _PillHardwareButton(
            icon: Icons.volume_up,
            label: 'Vol+',
            keycap: '↑/+',
            tooltip: 'Volume Up (${HardwareButton.volumeUp.evKeyName}) [↑ / +]',
            duration: motionDuration,
            onKeyChanged: (p) => onKeyChanged(HardwareButton.volumeUp, p),
          ),
          _PillHardwareButton(
            icon: Icons.volume_down,
            label: 'Vol−',
            keycap: '↓/−',
            tooltip:
                'Volume Down (${HardwareButton.volumeDown.evKeyName}) [↓ / −]',
            duration: motionDuration,
            onKeyChanged: (p) => onKeyChanged(HardwareButton.volumeDown, p),
          ),
          _PillHardwareButton(
            icon: Icons.power_settings_new,
            label: 'Power',
            keycap: 'P',
            accentColor: const Color(0xFFEF4444),
            tooltip: 'Power (${HardwareButton.power.evKeyName}) [P]',
            duration: motionDuration,
            onKeyChanged: (p) => onKeyChanged(HardwareButton.power, p),
          ),
        ],
      ),
    );
  }
}

class _PillHardwareButton extends StatefulWidget {
  const _PillHardwareButton({
    required this.icon,
    required this.label,
    required this.keycap,
    required this.tooltip,
    required this.duration,
    required this.onKeyChanged,
    this.isEmphasized = false,
    this.accentColor,
  });

  final IconData icon;
  final String label;
  final String keycap;
  final String tooltip;
  final Duration duration;
  final ValueChanged<bool> onKeyChanged;
  final bool isEmphasized;
  final Color? accentColor;

  @override
  State<_PillHardwareButton> createState() => _PillHardwareButtonState();
}

class _PillHardwareButtonState extends State<_PillHardwareButton> {
  bool _pressed = false;

  void _setPressed(bool next) {
    if (_pressed == next) return;
    setState(() => _pressed = next);
    widget.onKeyChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final fg = widget.accentColor ??
        (widget.isEmphasized ? scheme.primary : scheme.onSurface);
    final borderColor = widget.accentColor != null
        ? widget.accentColor!.withValues(alpha: _pressed ? 0.9 : 0.45)
        : (widget.isEmphasized
            ? scheme.primary.withValues(alpha: _pressed ? 0.95 : 0.65)
            : scheme.outlineVariant.withValues(alpha: _pressed ? 0.7 : 0.35));

    return Tooltip(
      message: widget.tooltip,
      child: AnimatedScale(
        scale: _pressed ? 0.93 : 1.0,
        duration: widget.duration,
        curve: Curves.easeOutCubic,
        child: Material(
          color: _pressed
              ? fg.withValues(alpha: 0.16)
              : (widget.isEmphasized
                  ? scheme.primary.withValues(alpha: 0.12)
                  : scheme.surfaceContainerHigh.withValues(alpha: 0.6)),
          shape: StadiumBorder(side: BorderSide(color: borderColor)),
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTapDown: (_) => _setPressed(true),
            onTapUp: (_) => _setPressed(false),
            onTapCancel: () => _setPressed(false),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(widget.icon, size: 14, color: fg),
                  const SizedBox(width: 4),
                  Text(
                    widget.label,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: fg,
                    ),
                  ),
                  const SizedBox(width: 5),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerLowest
                          .withValues(alpha: 0.75),
                      borderRadius: BorderRadius.circular(5),
                      border: Border.all(
                        color: scheme.outlineVariant.withValues(alpha: 0.4),
                      ),
                    ),
                    child: Text(
                      widget.keycap,
                      style: TextStyle(
                        fontFamily: 'Consolas',
                        fontSize: 9.2,
                        fontWeight: FontWeight.w600,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
