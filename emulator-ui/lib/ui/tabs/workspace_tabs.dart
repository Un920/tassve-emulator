import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../services/emulator_process_service.dart';
import '../../services/qemu_console_client.dart';
import '../../services/screen_stream_service.dart';
import '../../services/screenshot_service.dart';
import '../widgets/phone_stage.dart';

class _TabHeader extends StatelessWidget {
  const _TabHeader({
    required this.title,
    required this.subtitle,
    required this.badge,
  });

  final String title;
  final String subtitle;
  final String badge;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: scheme.primary.withValues(alpha: 0.16),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: scheme.primary.withValues(alpha: 0.45),
            ),
          ),
          child: Text(
            badge,
            style: theme.textTheme.labelSmall?.copyWith(
              color: scheme.primary,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }
}

class _CardIconBadge extends StatelessWidget {
  const _CardIconBadge({required this.icon});

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: 28,
      height: 28,
      decoration: BoxDecoration(
        color: scheme.primary.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(9),
        border: Border.all(
          color: scheme.primary.withValues(alpha: 0.35),
        ),
      ),
      child: Icon(icon, size: 16, color: scheme.primary),
    );
  }
}

/// Exact shared geometry for the 270-degree radial arc gauges.
class RadialGaugeGeometry {
  const RadialGaugeGeometry._();

  /// 135° (0.75 * pi) clockwise start angle.
  static const double startAngle = math.pi * 0.75;

  /// 270° (1.50 * pi) total clockwise sweep.
  static const double totalSweep = math.pi * 1.5;

  static const double ramTotalMb = 340.0;
  static const double ramHardwareCapMb = 270.0;
  static const double ramCapFraction = ramHardwareCapMb / ramTotalMb;

  /// Angle where a normalized [fraction] (0..1) falls along the gauge arc.
  static double angleForFraction(double fraction) {
    return startAngle + (totalSweep * fraction.clamp(0.0, 1.0));
  }

  /// Exact angle for the 270 MB GT-S5570I hardware cap on the 340 MB scale.
  static double get ramCapAngle => angleForFraction(ramCapFraction);

  /// Exact start angle of the orange reserved zone (270 MB -> 340 MB).
  static double get ramReservedStartAngle => ramCapAngle;

  /// Exact sweep angle of the orange reserved zone (270 MB -> 340 MB).
  static double get ramReservedSweep =>
      (startAngle + totalSweep) - ramReservedStartAngle;
}

/// Custom-painted radial arc gauge for CPU load and RAM budget cards.
class _RadialArcGauge extends StatelessWidget {
  const _RadialArcGauge({
    required this.value,
    required this.centerLabel,
    required this.centerSublabel,
    this.secondaryMarker,
    this.secondaryColor,
  });

  final double value;
  final String centerLabel;
  final String centerSublabel;
  final double? secondaryMarker;
  final Color? secondaryColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final clamped = value.clamp(0.0, 1.0);

    return LayoutBuilder(
      builder: (context, constraints) {
        final rawSize = math.min(constraints.maxWidth, constraints.maxHeight);
        final diameter = rawSize.clamp(96.0, 196.0);
        final strokeWidth = (diameter * 0.088).clamp(11.0, 15.0);
        final innerDiameter = diameter - (strokeWidth * 2) - 8;
        final textBoxSize = innerDiameter * 0.72;

        return Center(
          child: TweenAnimationBuilder<double>(
            tween: Tween<double>(begin: 0, end: clamped),
            duration: const Duration(milliseconds: 700),
            curve: Curves.easeOutCubic,
            builder: (context, animatedValue, _) {
              return SizedBox(
                width: diameter,
                height: diameter,
                child: CustomPaint(
                  painter: _RadialArcGaugePainter(
                    value: animatedValue,
                    strokeWidth: strokeWidth,
                    trackColor: scheme.primary.withValues(alpha: 0.14),
                    activeColor: scheme.primary,
                    glowColor: scheme.primary.withValues(alpha: 0.35),
                    secondaryMarker: secondaryMarker,
                    secondaryColor: secondaryColor ?? scheme.tertiary,
                  ),
                  child: Center(
                    child: SizedBox(
                      width: textBoxSize,
                      height: textBoxSize,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              centerLabel,
                              style: theme.textTheme.headlineMedium?.copyWith(
                                fontSize: 28,
                                fontWeight: FontWeight.w800,
                                color: scheme.onSurface,
                                height: 1.05,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              centerSublabel,
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontSize: 12.5,
                                color: scheme.onSurfaceVariant,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }
}

class _RadialArcGaugePainter extends CustomPainter {
  const _RadialArcGaugePainter({
    required this.value,
    required this.strokeWidth,
    required this.trackColor,
    required this.activeColor,
    required this.glowColor,
    this.secondaryMarker,
    required this.secondaryColor,
  });

  final double value;
  final double strokeWidth;
  final Color trackColor;
  final Color activeColor;
  final Color glowColor;
  final double? secondaryMarker;
  final Color secondaryColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    const startAngle = RadialGaugeGeometry.startAngle;
    const sweepTotal = RadialGaugeGeometry.totalSweep;
    const endAngle = startAngle + sweepTotal;

    // Reserve outer margin so the outward ceiling tick never clips.
    const outwardTickExtension = 6.0;
    final radius =
        (math.min(size.width, size.height) - strokeWidth) / 2 -
        outwardTickExtension;
    final rect = Rect.fromCircle(center: center, radius: radius);

    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, startAngle, sweepTotal, false, trackPaint);

    final marker = secondaryMarker;
    if (marker != null) {
      final capAngle = RadialGaugeGeometry.angleForFraction(marker);
      final reservedSweep = endAngle - capAngle;

      // Draw reserved zone with StrokeCap.butt so its leading edge terminates
      // cleanly right on capAngle with zero round-cap overhang.
      final reservePaint = Paint()
        ..color = secondaryColor.withValues(alpha: 0.48)
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.butt;
      canvas.drawArc(rect, capAngle, reservedSweep, false, reservePaint);

      // Cap only the outer terminal end with a matching circle.
      final endCapCenter = Offset(
        center.dx + radius * math.cos(endAngle),
        center.dy + radius * math.sin(endAngle),
      );
      canvas.drawCircle(
        endCapCenter,
        strokeWidth / 2,
        Paint()..color = secondaryColor.withValues(alpha: 0.48),
      );

      // Radial ceiling tick along the exact capAngle, extending flush from the
      // inner ring edge outward past the ring (never inward toward center text).
      final tickInner = Offset(
        center.dx + (radius - strokeWidth * 0.5) * math.cos(capAngle),
        center.dy + (radius - strokeWidth * 0.5) * math.sin(capAngle),
      );
      final tickOuter = Offset(
        center.dx +
            (radius + strokeWidth * 0.5 + outwardTickExtension) *
                math.cos(capAngle),
        center.dy +
            (radius + strokeWidth * 0.5 + outwardTickExtension) *
                math.sin(capAngle),
      );
      final tickPaint = Paint()
        ..color = secondaryColor
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(tickInner, tickOuter, tickPaint);
    }

    if (value > 0.005) {
      final glowPaint = Paint()
        ..color = glowColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth + 4
        ..strokeCap = StrokeCap.round
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);
      canvas.drawArc(rect, startAngle, sweepTotal * value, false, glowPaint);

      final activePaint = Paint()
        ..color = activeColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round;
      canvas.drawArc(rect, startAngle, sweepTotal * value, false, activePaint);
    }
  }

  @override
  bool shouldRepaint(covariant _RadialArcGaugePainter oldDelegate) {
    return oldDelegate.value != value ||
        oldDelegate.strokeWidth != strokeWidth ||
        oldDelegate.activeColor != activeColor ||
        oldDelegate.trackColor != trackColor ||
        oldDelegate.secondaryMarker != secondaryMarker ||
        oldDelegate.secondaryColor != secondaryColor;
  }
}

class _SpecChip extends StatelessWidget {
  const _SpecChip(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest.withValues(alpha: 0.78),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: scheme.primary.withValues(alpha: 0.24),
          ),
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 11.5,
            fontFamily: 'Consolas',
            fontWeight: FontWeight.w600,
            color: scheme.onSurface,
          ),
        ),
      ),
    );
  }
}

class _BreakdownPill extends StatelessWidget {
  const _BreakdownPill({
    required this.label,
    required this.value,
    required this.dotColor,
  });

  final String label;
  final String value;
  final Color dotColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerLowest.withValues(alpha: 0.8),
          borderRadius: BorderRadius.circular(9),
          border: Border.all(
            color: scheme.outlineVariant.withValues(alpha: 0.35),
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: dotColor,
              ),
            ),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                '$label $value',
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelMedium?.copyWith(
                  fontFamily: 'Consolas',
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Tab 1: Balanced 2x2 Dashboard grid (zero scrolling at 16:9).
class DashboardTab extends StatelessWidget {
  const DashboardTab({
    super.key,
    required this.emulatorService,
  });

  final EmulatorProcessService emulatorService;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: emulatorService,
      builder: (context, _) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _TabHeader(
                title: 'Dashboard',
                subtitle: 'M1.3 baseline telemetry • Live charts in M2.3',
                badge: 'M2.3 Preview',
              ),
              const SizedBox(height: 12),
              Expanded(
                child: Column(
                  children: [
                    // Top row: CPU Load + RAM Budget
                    const Expanded(
                      flex: 58,
                      child: Row(
                        children: [
                          Expanded(child: _CpuLoadCard()),
                          SizedBox(width: 12),
                          Expanded(child: _RamBudgetCard()),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    // Bottom row: Storage Partitions + Active Session
                    Expanded(
                      flex: 42,
                      child: Row(
                        children: [
                          const Expanded(child: _StorageCard()),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _ActiveSessionCard(
                              emulatorService: emulatorService,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _CpuLoadCard extends StatelessWidget {
  const _CpuLoadCard();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const _CardIconBadge(icon: Icons.memory),
                const SizedBox(width: 8),
                Text(
                  'CPU Load',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Spacer(),
                Text(
                  'Baseline',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            const Expanded(
              child: _RadialArcGauge(
                value: 0.09,
                centerLabel: '9%',
                centerSublabel: 'busy • 91% idle',
              ),
            ),
            const SizedBox(height: 6),
            const Row(
              children: [
                _SpecChip('BCM21553'),
                SizedBox(width: 5),
                _SpecChip('ARMv6'),
                SizedBox(width: 5),
                _SpecChip('1 Core'),
                SizedBox(width: 5),
                _SpecChip('832 MHz'),
              ],
            ),
            const SizedBox(height: 7),
            Row(
              children: [
                _BreakdownPill(
                  label: 'Usr',
                  value: '6%',
                  dotColor: scheme.primary,
                ),
                const SizedBox(width: 6),
                _BreakdownPill(
                  label: 'Sys',
                  value: '3%',
                  dotColor: scheme.tertiary,
                ),
                const SizedBox(width: 6),
                _BreakdownPill(
                  label: 'Idle',
                  value: '91%',
                  dotColor: scheme.outline,
                ),
              ],
            ),
            const SizedBox(height: 7),
            // Reserved mini sparkline strip for M2.3 (same height as RAM note)
            Container(
              height: 28,
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerLowest.withValues(alpha: 0.8),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: scheme.primary.withValues(alpha: 0.22),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.show_chart,
                    size: 14,
                    color: scheme.primary,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'M2.3 /proc/stat live sparkline',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontFamily: 'Consolas',
                        fontSize: 11,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RamBudgetCard extends StatelessWidget {
  const _RamBudgetCard();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    const amberReserve = Color(0xFFF59E0B);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const _CardIconBadge(icon: Icons.developer_board),
                const SizedBox(width: 8),
                Text(
                  'RAM Budget',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Spacer(),
                Text(
                  '270 MB cap',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            const Expanded(
              child: _RadialArcGauge(
                value: 126 / RadialGaugeGeometry.ramTotalMb,
                centerLabel: '126 MB',
                centerSublabel: 'PSS / 270 cap',
                secondaryMarker: RadialGaugeGeometry.ramCapFraction,
                secondaryColor: amberReserve,
              ),
            ),
            const SizedBox(height: 6),
            const Row(
              children: [
                _SpecChip('QEMU 340M'),
                SizedBox(width: 5),
                _SpecChip('HW 270M'),
                SizedBox(width: 5),
                _SpecChip('Rsv 70M'),
              ],
            ),
            const SizedBox(height: 7),
            Row(
              children: [
                _BreakdownPill(
                  label: 'Free',
                  value: '143M',
                  dotColor: scheme.primary,
                ),
                const SizedBox(width: 6),
                _BreakdownPill(
                  label: 'Cache',
                  value: '85M',
                  dotColor: scheme.secondary,
                ),
                const SizedBox(width: 6),
                const _BreakdownPill(
                  label: 'Rsv',
                  value: '70M',
                  dotColor: amberReserve,
                ),
              ],
            ),
            const SizedBox(height: 7),
            // Concise single-line strip matching CPU sparkline strip height
            Container(
              height: 28,
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: amberReserve.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: amberReserve.withValues(alpha: 0.38),
                ),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.info_outline,
                    size: 14,
                    color: amberReserve,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      '70M GPU reserve = 340M floor − 270M cap',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontFamily: 'Consolas',
                        fontSize: 11,
                        color: scheme.onSurface,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StorageCard extends StatelessWidget {
  const _StorageCard();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const _CardIconBadge(icon: Icons.storage_outlined),
                const SizedBox(width: 8),
                Text(
                  'Storage Partitions',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            const Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _StorageRow(
                    mount: '/system',
                    usage: '161M / 775M  (21%)',
                    fraction: 161 / 775,
                  ),
                  _StorageRow(
                    mount: '/data',
                    usage: '6M / 174M  (3%)',
                    fraction: 6 / 174,
                  ),
                  _StorageRow(
                    mount: '/cache',
                    usage: '1M / 64M  (2%)',
                    fraction: 1 / 64,
                  ),
                  _StorageRow(
                    mount: '/mnt/sdcard',
                    usage: '24K / 509M  (<1%)',
                    fraction: 0.015,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ActiveSessionCard extends StatelessWidget {
  const _ActiveSessionCard({required this.emulatorService});

  final EmulatorProcessService emulatorService;

  Color _statusPillColor(BuildContext context, EmulatorState state) {
    final scheme = Theme.of(context).colorScheme;
    switch (state) {
      case EmulatorState.running:
        return const Color(0xFF10B981);
      case EmulatorState.starting:
      case EmulatorState.booting:
        return const Color(0xFFF59E0B);
      case EmulatorState.error:
        return scheme.error;
      case EmulatorState.stopped:
      case EmulatorState.stopping:
        return scheme.outline;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final state = emulatorService.state;
    final statusColor = _statusPillColor(context, state);
    final bootDuration = emulatorService.lastBootDuration;
    final bootText = bootDuration == null
        ? '39.2 s (M1.3)'
        : '${(bootDuration.inMilliseconds / 1000).toStringAsFixed(1)} s';

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const _CardIconBadge(icon: Icons.hub_outlined),
                const SizedBox(width: 8),
                Text(
                  'Active Session',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'State',
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontSize: 13,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: statusColor.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: statusColor.withValues(alpha: 0.45),
                          ),
                        ),
                        child: Text(
                          state.label,
                          style: theme.textTheme.labelMedium?.copyWith(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: statusColor,
                          ),
                        ),
                      ),
                    ],
                  ),
                  Divider(
                    height: 1,
                    color: scheme.outlineVariant.withValues(alpha: 0.35),
                  ),
                  _KeyValueLine(
                    label: 'ADB Serial',
                    value: emulatorService.activeSerial,
                  ),
                  Divider(
                    height: 1,
                    color: scheme.outlineVariant.withValues(alpha: 0.35),
                  ),
                  _KeyValueLine(
                    label: 'QEMU Console',
                    value: '127.0.0.1:${emulatorService.consolePort} '
                        '(${emulatorService.isConsoleReachable ? 'Online' : 'Idle'})',
                  ),
                  Divider(
                    height: 1,
                    color: scheme.outlineVariant.withValues(alpha: 0.35),
                  ),
                  _KeyValueLine(
                    label: 'Last Boot',
                    value: bootText,
                  ),
                  Divider(
                    height: 1,
                    color: scheme.outlineVariant.withValues(alpha: 0.35),
                  ),
                  const _KeyValueLine(
                    label: 'Display Spec',
                    value: '240×320 @ 120 dpi',
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Tab 2: Logcat (M2.3 preview placeholder).
class LogcatTab extends StatelessWidget {
  const LogcatTab({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _TabHeader(
            title: 'Logcat',
            subtitle: 'Filtered live ADB logcat streaming lands in Milestone 2.3.',
            badge: 'M2.3 Preview',
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: ['V', 'D', 'I', 'W', 'E']
                .map(
                  (level) => FilterChip(
                    label: Text(level),
                    selected: level == 'W' || level == 'E',
                    onSelected: null,
                  ),
                )
                .toList(),
          ),
          const SizedBox(height: 14),
          Card(
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerLowest,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Awaiting M2.3 adb -s <serial> logcat stream...',
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontFamily: 'Consolas',
                      color: scheme.primary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'I/SystemServer  (  102): Ready for live log streaming\n'
                    'D/TassVE        (    0): Target API 15 (Android 4.0.4)\n'
                    'W/Workbench     (    0): Search, tag filters & export in M2.3',
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontFamily: 'Consolas',
                      color: scheme.onSurfaceVariant,
                      height: 1.55,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Tab 3: Checkpoints (M2.3 preview placeholder).
class CheckpointsTab extends StatelessWidget {
  const CheckpointsTab({
    super.key,
    required this.emulatorService,
  });

  final EmulatorProcessService emulatorService;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _TabHeader(
            title: 'Checkpoints',
            subtitle: 'Offline SHA256-verified AVD disk checkpoints '
                '(QEMU1 live snapshots are unsupported).',
            badge: 'M2.3 Preview',
          ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const _CardIconBadge(icon: Icons.save_outlined),
                      const SizedBox(width: 10),
                      Text(
                        'm1_clean',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const Spacer(),
                      Text(
                        '22.28 MB',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: scheme.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Baseline clean ICS checkpoint created via '
                    'scripts\\checkpoint_avd.ps1. Save/Restore buttons will be '
                    'wired directly in Milestone 2.3.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Script: ${emulatorService.paths.checkpointScriptPath}',
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontFamily: 'Consolas',
                      color: scheme.primary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Tab 4: Tools (Working QEMU Console Ping + EV_KEY table + M2.2/M2.3 previews).
class ToolsTab extends StatefulWidget {
  const ToolsTab({
    super.key,
    required this.emulatorService,
  });

  final EmulatorProcessService emulatorService;

  @override
  State<ToolsTab> createState() => _ToolsTabState();
}

class _ToolsTabState extends State<ToolsTab> {
  bool _pinging = false;

  Future<void> _handlePing() async {
    setState(() => _pinging = true);
    try {
      await widget.emulatorService.pingConsole();
    } finally {
      if (mounted) {
        setState(() => _pinging = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return ListenableBuilder(
      listenable: widget.emulatorService,
      builder: (context, _) {
        final service = widget.emulatorService;
        final events = service.recentEvents;

        return SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _TabHeader(
                title: 'Tools',
                subtitle: 'Live QEMU1 console diagnostics, screen stream metrics '
                    '& instant PNG screenshots.',
                badge: 'M2.2 Live',
              ),
              const SizedBox(height: 16),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const _CardIconBadge(icon: Icons.terminal),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'QEMU Console Ping / AVD Status',
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          FilledButton.icon(
                            onPressed: _pinging ? null : _handlePing,
                            icon: _pinging
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(Icons.network_ping, size: 18),
                            label: const Text('Ping :5554'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'Authenticates silently using '
                        '%USERPROFILE%\\.emulator_console_auth_token and sends '
                        '`avd status` to 127.0.0.1:${service.consolePort}.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: scheme.surfaceContainerLowest,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: scheme.primary.withValues(alpha: 0.25),
                          ),
                        ),
                        child: Text(
                          service.lastPingSummary ??
                              'Click "Ping :5554" to test authenticated QEMU1 '
                                  'console connectivity.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontFamily: 'Consolas',
                            color: service.isConsoleReachable
                                ? const Color(0xFF10B981)
                                : scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const _CardIconBadge(icon: Icons.keyboard_outlined),
                          const SizedBox(width: 10),
                          Text(
                            'Verified Hardware Keys & Shortcuts',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: HardwareButton.values.map((button) {
                          return Chip(
                            avatar: Icon(
                              Icons.check_circle_outline,
                              size: 16,
                              color: scheme.primary,
                            ),
                            label: Text(
                              '${button.label}: ${button.evKeyName} '
                              '(API ${button.androidKeyCode})',
                              style: const TextStyle(
                                fontFamily: 'Consolas',
                                fontSize: 11,
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              ListenableBuilder(
                listenable: service.screenStream,
                builder: (context, _) {
                  final stream = service.screenStream;
                  final metrics = stream.metrics;
                  final hasFrame = stream.currentFrame != null;
                  final formatInfo = metrics.width > 0
                      ? '${metrics.width}×${metrics.height} ${metrics.pixelFormat}'
                      : '240×320 RGB565';
                  final perfInfo = stream.status == ScreenStreamStatus.streaming
                      ? '${metrics.fps.toStringAsFixed(1)} fps • '
                          '${metrics.lastDecodeMs.toStringAsFixed(1)} ms decode'
                      : stream.status.label;

                  return Card(
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const _CardIconBadge(
                                icon: Icons.screenshot_outlined,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  'Live Screen Stream & 1-Click Screenshot',
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              FilledButton.icon(
                                onPressed: hasFrame
                                    ? () => unawaited(
                                          captureAndNotifyScreenshot(
                                            context,
                                            service,
                                          ),
                                        )
                                    : null,
                                icon: const Icon(
                                  Icons.camera_alt_outlined,
                                  size: 18,
                                ),
                                label: const Text('Screenshot PNG'),
                              ),
                              const SizedBox(width: 8),
                              OutlinedButton.icon(
                                onPressed: () => unawaited(
                                  ScreenshotService.openFolderInExplorer(
                                    service.paths.screenshotsDir,
                                  ),
                                ),
                                icon: const Icon(
                                  Icons.folder_open_outlined,
                                  size: 18,
                                ),
                                label: const Text('Open Folder'),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Text(
                            'Stream (${stream.transportLabel} 127.0.0.1:${service.vncPort}): '
                            '$formatInfo • $perfInfo\n'
                            'Output: ${service.paths.screenshotsDir}',
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontFamily: 'Consolas',
                              color: scheme.onSurfaceVariant,
                              height: 1.45,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
              if (events.isNotEmpty) ...[
                const SizedBox(height: 12),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Recent Control Plane Events',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 6),
                        for (final line in events.take(8))
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 2),
                            child: Text(
                              line,
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontFamily: 'Consolas',
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _StorageRow extends StatelessWidget {
  const _StorageRow({
    required this.mount,
    required this.usage,
    required this.fraction,
  });

  final String mount;
  final String usage;
  final double fraction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              mount,
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: 13.5,
                fontFamily: 'Consolas',
                fontWeight: FontWeight.w600,
                color: scheme.onSurface,
              ),
            ),
            Text(
              usage,
              textAlign: TextAlign.right,
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: 13,
                color: scheme.onSurfaceVariant,
                fontFamily: 'Consolas',
              ),
            ),
          ],
        ),
        const SizedBox(height: 5),
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: LinearProgressIndicator(
            value: fraction,
            minHeight: 10,
          ),
        ),
      ],
    );
  }
}

class _KeyValueLine extends StatelessWidget {
  const _KeyValueLine({
    required this.label,
    required this.value,
  });

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: theme.textTheme.bodySmall?.copyWith(
            fontSize: 13,
            color: scheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(width: 12),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.right,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              fontSize: 13,
              fontFamily: 'Consolas',
              fontWeight: FontWeight.w600,
              color: scheme.onSurface,
            ),
          ),
        ),
      ],
    );
  }
}
