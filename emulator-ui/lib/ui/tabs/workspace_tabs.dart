import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../services/emulator_process_service.dart';
import '../../services/qemu_console_client.dart';
import '../../services/screen_stream_service.dart';
import '../../services/screenshot_service.dart';
import '../../services/telemetry_service.dart';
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
}

/// Custom-painted radial arc gauge for CPU load and RAM budget cards.
class _RadialArcGauge extends StatelessWidget {
  const _RadialArcGauge({
    required this.value,
    required this.centerLabel,
    this.activeColorOverride,
    this.cutoffMarker,
    this.cutoffColor,
  });

  final double value;
  final String centerLabel;
  final Color? activeColorOverride;
  final double? cutoffMarker;
  final Color? cutoffColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final clamped = value.clamp(0.0, 1.0);
    final activeColor = activeColorOverride ?? scheme.primary;

    return LayoutBuilder(
      builder: (context, constraints) {
        final rawSize = math.min(constraints.maxWidth, constraints.maxHeight);
        final diameter = rawSize.clamp(84.0, 196.0);
        final strokeWidth = (diameter * 0.088).clamp(10.0, 14.5);
        final innerDiameter = diameter - (strokeWidth * 2) - 8;
        final textBoxSize = innerDiameter * 0.72;

        return Center(
          child: TweenAnimationBuilder<double>(
            tween: Tween<double>(begin: 0, end: clamped),
            duration: const Duration(milliseconds: 500),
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
                    activeColor: activeColor,
                    glowColor: activeColor.withValues(alpha: 0.35),
                    cutoffMarker: cutoffMarker,
                    cutoffColor: cutoffColor ?? scheme.primary,
                  ),
                  child: Center(
                    child: SizedBox(
                      width: textBoxSize,
                      height: textBoxSize,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          centerLabel,
                          style: theme.textTheme.headlineMedium?.copyWith(
                            fontSize: 30,
                            fontWeight: FontWeight.w800,
                            color: scheme.onSurface,
                            height: 1.05,
                          ),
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
    this.cutoffMarker,
    required this.cutoffColor,
  });

  final double value;
  final double strokeWidth;
  final Color trackColor;
  final Color activeColor;
  final Color glowColor;
  final double? cutoffMarker;
  final Color cutoffColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    const startAngle = RadialGaugeGeometry.startAngle;
    const sweepTotal = RadialGaugeGeometry.totalSweep;

    // Reserve outer margin so the centered cutoff line never clips.
    const cutoffOverhang = 4.0;
    final radius =
        (math.min(size.width, size.height) - strokeWidth) / 2 - cutoffOverhang;
    final rect = Rect.fromCircle(center: center, radius: radius);

    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, startAngle, sweepTotal, false, trackPaint);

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

    // Crisp mathematically centered radial cutoff marker line at the hardware
    // cap (no orange reserved-zone end arc).
    final marker = cutoffMarker;
    if (marker != null) {
      final capAngle = RadialGaugeGeometry.angleForFraction(marker);
      final innerR = radius - (strokeWidth * 0.5) - cutoffOverhang;
      final outerR = radius + (strokeWidth * 0.5) + cutoffOverhang;
      final cosA = math.cos(capAngle);
      final sinA = math.sin(capAngle);
      final tickInner = Offset(
        center.dx + innerR * cosA,
        center.dy + innerR * sinA,
      );
      final tickOuter = Offset(
        center.dx + outerR * cosA,
        center.dy + outerR * sinA,
      );
      final tickPaint = Paint()
        ..color = cutoffColor
        ..strokeWidth = 2.6
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(tickInner, tickOuter, tickPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _RadialArcGaugePainter oldDelegate) {
    return oldDelegate.value != value ||
        oldDelegate.strokeWidth != strokeWidth ||
        oldDelegate.activeColor != activeColor ||
        oldDelegate.trackColor != trackColor ||
        oldDelegate.cutoffMarker != cutoffMarker ||
        oldDelegate.cutoffColor != cutoffColor;
  }
}

class _HeaderPill extends StatelessWidget {
  const _HeaderPill(
    this.label, {
    this.colorOverride,
  });

  final String label;
  final Color? colorOverride;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final accent = colorOverride ?? scheme.primary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: accent.withValues(alpha: 0.34),
        ),
      ),
      child: Text(
        label,
        maxLines: 1,
        softWrap: false,
        style: TextStyle(
          fontSize: 9.8,
          fontFamily: 'Consolas',
          fontWeight: FontWeight.w700,
          color: accent,
        ),
      ),
    );
  }
}

class _MetricBarRow extends StatelessWidget {
  const _MetricBarRow({
    required this.label,
    required this.valueLabel,
    required this.fraction,
    required this.barColor,
  });

  final String label;
  final String valueLabel;
  final double fraction;
  final Color barColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final clamped = fraction.clamp(0.0, 1.0);

    return Row(
      children: [
        SizedBox(
          width: 44,
          child: Text(
            label,
            maxLines: 1,
            style: theme.textTheme.labelSmall?.copyWith(
              color: scheme.onSurfaceVariant,
              fontWeight: FontWeight.w600,
              fontSize: 11,
            ),
          ),
        ),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: TweenAnimationBuilder<double>(
              tween: Tween<double>(begin: 0, end: clamped),
              duration: const Duration(milliseconds: 360),
              curve: Curves.easeOutCubic,
              builder: (context, animVal, _) {
                return LinearProgressIndicator(
                  value: animVal,
                  minHeight: 7,
                  color: barColor,
                  backgroundColor: barColor.withValues(alpha: 0.14),
                );
              },
            ),
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(
          width: 42,
          child: Text(
            valueLabel,
            textAlign: TextAlign.right,
            maxLines: 1,
            style: theme.textTheme.labelSmall?.copyWith(
              fontFamily: 'Consolas',
              fontWeight: FontWeight.w700,
              fontSize: 11,
              color: scheme.onSurface,
            ),
          ),
        ),
      ],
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
    final telemetry = emulatorService.telemetryService;
    final merged = Listenable.merge(<Listenable>[emulatorService, telemetry]);

    return ListenableBuilder(
      listenable: merged,
      builder: (context, _) {
        final telStatus = telemetry.status;
        final isLive = telStatus == TelemetryStatus.live;
        final pillColor = isLive
            ? const Color(0xFF10B981)
            : (telStatus == TelemetryStatus.connecting
                ? const Color(0xFFF59E0B)
                : Theme.of(context).colorScheme.outline);

        return Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Text(
                    'Dashboard',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                  const Spacer(),
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: pillColor.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: pillColor.withValues(alpha: 0.45),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 6,
                          height: 6,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: pillColor,
                          ),
                        ),
                        const SizedBox(width: 5),
                        Text(
                          telStatus.label,
                          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                                color: pillColor,
                                fontWeight: FontWeight.w700,
                              ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Expanded(
                child: Column(
                  children: [
                    // Top row: CPU Load + RAM Budget
                    Expanded(
                      flex: 58,
                      child: Row(
                        children: [
                          Expanded(child: _CpuLoadCard(telemetry: telemetry)),
                          const SizedBox(width: 12),
                          Expanded(child: _RamBudgetCard(telemetry: telemetry)),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    // Bottom row: Storage Partitions + Active Session
                    Expanded(
                      flex: 42,
                      child: Row(
                        children: [
                          Expanded(child: _StorageCard(telemetry: telemetry)),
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

class _CpuSparklinePainter extends CustomPainter {
  const _CpuSparklinePainter({
    required this.samples,
    required this.lineColor,
    required this.fillColor,
  });

  final List<double> samples;
  final Color lineColor;
  final Color fillColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (samples.length < 2) return;
    final path = Path();
    final stepX = size.width / 59.0;
    final startOffset = (60 - samples.length) * stepX;

    for (var i = 0; i < samples.length; i++) {
      final x = startOffset + (i * stepX);
      final normalized = (samples[i] / 100.0).clamp(0.0, 1.0);
      final y = size.height - (normalized * (size.height - 4)) - 2;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }

    final fillPath = Path.from(path)
      ..lineTo(startOffset + ((samples.length - 1) * stepX), size.height)
      ..lineTo(startOffset, size.height)
      ..close();

    final fillPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [fillColor.withValues(alpha: 0.35), fillColor.withValues(alpha: 0.02)],
      ).createShader(Offset.zero & size);
    canvas.drawPath(fillPath, fillPaint);

    final linePaint = Paint()
      ..color = lineColor
      ..strokeWidth = 1.6
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(path, linePaint);
  }

  @override
  bool shouldRepaint(covariant _CpuSparklinePainter oldDelegate) {
    return oldDelegate.samples != samples || oldDelegate.lineColor != lineColor;
  }
}

class _CpuLoadCard extends StatelessWidget {
  const _CpuLoadCard({required this.telemetry});

  final TelemetryService telemetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final cpu = telemetry.latestCpu;
    final busyPct = cpu?.totalBusyPct ?? 0.0;
    final userPct = cpu?.userPct ?? 0.0;
    final sysPct = cpu?.systemPct ?? 0.0;
    final history = telemetry.cpuHistory;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Stack(
                children: [
                  Positioned.fill(
                    top: 24,
                    child: LayoutBuilder(
                      builder: (context, gaugeBox) {
                        final sidePad = gaugeBox.maxWidth < 340 ? 52.0 : 12.0;
                        return Padding(
                          padding: EdgeInsets.symmetric(horizontal: sidePad),
                          child: _RadialArcGauge(
                            value: cpu == null
                                ? 0.0
                                : (busyPct / 100.0).clamp(0.0, 1.0),
                            centerLabel:
                                cpu == null ? '--' : '${busyPct.round()}%',
                          ),
                        );
                      },
                    ),
                  ),
                  Positioned(
                    top: 0,
                    left: 0,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const _CardIconBadge(icon: Icons.memory),
                        const SizedBox(width: 8),
                        Text(
                          'CPU Load',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Positioned(
                    top: 0,
                    right: 0,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        _HeaderPill('BCM21553'),
                        SizedBox(height: 3),
                        _HeaderPill('ARMv6'),
                        SizedBox(height: 3),
                        _HeaderPill('1 Core'),
                        SizedBox(height: 3),
                        _HeaderPill('832 MHz'),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            _MetricBarRow(
              label: 'Usr',
              valueLabel: cpu == null ? '--' : '${userPct.round()}%',
              fraction: cpu == null ? 0.0 : (userPct / 100.0),
              barColor: scheme.primary,
            ),
            const SizedBox(height: 6),
            _MetricBarRow(
              label: 'Sys',
              valueLabel: cpu == null ? '--' : '${sysPct.round()}%',
              fraction: cpu == null ? 0.0 : (sysPct / 100.0),
              barColor: scheme.tertiary,
            ),
            const SizedBox(height: 10),
            Container(
              height: 54,
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerLowest.withValues(alpha: 0.8),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: scheme.primary.withValues(alpha: 0.22),
                ),
              ),
              child: history.length >= 2
                  ? CustomPaint(
                      painter: _CpuSparklinePainter(
                        samples: history,
                        lineColor: scheme.primary,
                        fillColor: scheme.primary,
                      ),
                    )
                  : Center(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.show_chart,
                            size: 15,
                            color: scheme.primary.withValues(alpha: 0.65),
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              'Waiting for /proc/stat 60s history…',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelSmall?.copyWith(
                                fontFamily: 'Consolas',
                                fontSize: 10.5,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RamBudgetCard extends StatelessWidget {
  const _RamBudgetCard({required this.telemetry});

  final TelemetryService telemetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    const amberReserve = Color(0xFFF59E0B);

    final mem = telemetry.latestMemory;
    final usedMb = mem?.activeUsedMb ?? 0.0;
    final freeMb = mem?.freeMb ?? 0.0;
    final cachedMb = mem?.cachedMb ?? 0.0;
    final rsvMb = mem?.reservedGapMb ?? 0.0;
    final totalMb = mem?.totalMb ?? RadialGaugeGeometry.ramTotalMb;
    final barScaleMb = totalMb > 0 ? totalMb : RadialGaugeGeometry.ramTotalMb;

    final Color activeArcColor = mem == null
        ? scheme.primary
        : (usedMb >= MemorySnapshot.hardwareCapMb
            ? scheme.error
            : (usedMb >= 230.0 ? amberReserve : scheme.primary));

    final qemuLabel = mem == null ? 'QEMU --M' : 'QEMU ${totalMb.round()}M';
    final rsvLabel = mem == null ? 'Rsv --M' : 'Rsv ${rsvMb.round()}M';

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Stack(
                children: [
                  Positioned.fill(
                    top: 24,
                    child: LayoutBuilder(
                      builder: (context, gaugeBox) {
                        final sidePad = gaugeBox.maxWidth < 340 ? 52.0 : 12.0;
                        return Padding(
                          padding: EdgeInsets.symmetric(horizontal: sidePad),
                          child: _RadialArcGauge(
                            value: mem == null
                                ? 0.0
                                : (usedMb / RadialGaugeGeometry.ramTotalMb)
                                    .clamp(0.0, 1.0),
                            centerLabel:
                                mem == null ? '--' : '${usedMb.round()} MB',
                            activeColorOverride: activeArcColor,
                            cutoffMarker: RadialGaugeGeometry.ramCapFraction,
                            cutoffColor: scheme.primary,
                          ),
                        );
                      },
                    ),
                  ),
                  Positioned(
                    top: 0,
                    left: 0,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const _CardIconBadge(icon: Icons.developer_board),
                        const SizedBox(width: 8),
                        Text(
                          'RAM Budget',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Tooltip(
                          message:
                              '70 MB GPU reserve (QEMU 340M floor vs 270M GT-S5570I hardware cap)',
                          child: Icon(
                            Icons.info_outline,
                            size: 15,
                            color:
                                scheme.onSurfaceVariant.withValues(alpha: 0.78),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Positioned(
                    top: 0,
                    right: 0,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        _HeaderPill(qemuLabel),
                        const SizedBox(height: 3),
                        const _HeaderPill('HW 270M'),
                        const SizedBox(height: 3),
                        _HeaderPill(rsvLabel),
                        const SizedBox(height: 3),
                        _HeaderPill(
                          '270 MB cap',
                          colorOverride: activeArcColor,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            _MetricBarRow(
              label: 'Active',
              valueLabel: mem == null ? '--' : '${usedMb.round()}M',
              fraction: mem == null ? 0.0 : (usedMb / barScaleMb),
              barColor: activeArcColor,
            ),
            const SizedBox(height: 6),
            _MetricBarRow(
              label: 'Cache',
              valueLabel: mem == null ? '--' : '${cachedMb.round()}M',
              fraction: mem == null ? 0.0 : (cachedMb / barScaleMb),
              barColor: scheme.secondary,
            ),
            const SizedBox(height: 6),
            _MetricBarRow(
              label: 'Free',
              valueLabel: mem == null ? '--' : '${freeMb.round()}M',
              fraction: mem == null ? 0.0 : (freeMb / barScaleMb),
              barColor: scheme.primary,
            ),
          ],
        ),
      ),
    );
  }
}

class _StorageCard extends StatelessWidget {
  const _StorageCard({required this.telemetry});

  final TelemetryService telemetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final livePartitions = telemetry.storagePartitions;
    final rows = livePartitions.isNotEmpty
        ? livePartitions
            .map(
              (p) => _StorageRow(
                mount: p.mount,
                usage: '${p.usedLabel} / ${p.totalLabel}  (${p.percent}%)',
                fraction: p.fraction,
              ),
            )
            .toList()
        : const <Widget>[
            _StorageRow(
              mount: '/system',
              usage: '-- / --',
              fraction: 0.0,
            ),
            _StorageRow(
              mount: '/data',
              usage: '-- / --',
              fraction: 0.0,
            ),
            _StorageRow(
              mount: '/cache',
              usage: '-- / --',
              fraction: 0.0,
            ),
            _StorageRow(
              mount: '/mnt/sdcard',
              usage: '-- / --',
              fraction: 0.0,
            ),
          ];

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
                Expanded(
                  child: Text(
                    'Storage Partitions',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: rows,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ActiveSessionCard extends StatefulWidget {
  const _ActiveSessionCard({required this.emulatorService});

  final EmulatorProcessService emulatorService;

  @override
  State<_ActiveSessionCard> createState() => _ActiveSessionCardState();
}

class _ActiveSessionCardState extends State<_ActiveSessionCard> {
  Timer? _uptimeTimer;

  @override
  void initState() {
    super.initState();
    _uptimeTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && widget.emulatorService.runningSince != null) {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _uptimeTimer?.cancel();
    super.dispose();
  }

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

  String _formatUptime(DateTime? since) {
    if (since == null) return '—';
    final d = DateTime.now().difference(since);
    final mm = d.inMinutes.toString().padLeft(2, '0');
    final ss = (d.inSeconds % 60).toString().padLeft(2, '0');
    return '$mm:$ss';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final svc = widget.emulatorService;
    final merged = Listenable.merge(<Listenable>[
      svc,
      svc.screenStream,
      svc.slotService,
    ]);

    return ListenableBuilder(
      listenable: merged,
      builder: (context, _) {
        final state = svc.state;
        final activeSlot = svc.slotService.activeSlot;
        final statusColor = _statusPillColor(context, state);
        final bootDuration = svc.lastBootDuration;
        final bootText = bootDuration == null
            ? '—'
            : '${(bootDuration.inMilliseconds / 1000).toStringAsFixed(1)} s';
        final stream = svc.screenStream;
        final fpsText = stream.status == ScreenStreamStatus.streaming
            ? '${stream.transportLabel} • ${stream.metrics.fps.toStringAsFixed(1)} fps'
            : stream.status.label;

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
                    Flexible(
                      child: Text(
                        'Active Session',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: scheme.primary.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: scheme.primary.withValues(alpha: 0.35),
                            ),
                          ),
                          child: Text(
                            activeSlot.androidApiBadge,
                            maxLines: 1,
                            softWrap: false,
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontSize: 10.5,
                              color: scheme.primary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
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
                        label: 'ROM Slot',
                        value: activeSlot.name,
                      ),
                      Divider(
                        height: 1,
                        color: scheme.outlineVariant.withValues(alpha: 0.35),
                      ),
                      _KeyValueLine(
                        label: 'Display Stream',
                        value: fpsText,
                      ),
                      Divider(
                        height: 1,
                        color: scheme.outlineVariant.withValues(alpha: 0.35),
                      ),
                      _KeyValueLine(
                        label: 'Uptime / Boot',
                        value: '${_formatUptime(svc.runningSince)}  •  $bootText',
                      ),
                      Divider(
                        height: 1,
                        color: scheme.outlineVariant.withValues(alpha: 0.35),
                      ),
                      _KeyValueLine(
                        label: 'ADB Serial',
                        value: svc.activeSerial,
                      ),
                      Divider(
                        height: 1,
                        color: scheme.outlineVariant.withValues(alpha: 0.35),
                      ),
                      _KeyValueLine(
                        label: 'QEMU Console',
                        value: '127.0.0.1:${svc.consolePort} • '
                            '${svc.isConsoleReachable ? 'Online' : 'Idle'}',
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Tab 4: Tools (Working QEMU Console Ping + EV_KEY table + Screenshot + APK/Text).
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
  final TextEditingController _apkPathController = TextEditingController();
  final TextEditingController _sendTextController = TextEditingController();
  bool _pinging = false;
  bool _installingApk = false;
  bool _sendingText = false;
  String? _apkResult;
  bool _apkOk = false;
  String? _sendTextResult;
  bool _sendTextOk = false;

  @override
  void dispose() {
    _apkPathController.dispose();
    _sendTextController.dispose();
    super.dispose();
  }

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

  Future<void> _handleBrowseApk() async {
    final picked = await widget.emulatorService.pickLocalApkPath();
    if (picked != null && mounted) {
      setState(() => _apkPathController.text = picked);
    }
  }

  Future<void> _handleInstallApk() async {
    setState(() {
      _installingApk = true;
      _apkResult = 'Installing APK...';
    });
    try {
      final res =
          await widget.emulatorService.installApk(_apkPathController.text);
      if (mounted) {
        setState(() {
          _apkOk = res.ok;
          _apkResult = res.combinedOutput.isEmpty
              ? (res.ok ? 'Success' : 'Failed (exit ${res.exitCode})')
              : res.combinedOutput;
        });
      }
    } finally {
      if (mounted) {
        setState(() => _installingApk = false);
      }
    }
  }

  Future<void> _handleSendText() async {
    final text = _sendTextController.text;
    if (text.isEmpty) return;
    setState(() => _sendingText = true);
    try {
      final res = await widget.emulatorService.sendInputText(text);
      if (mounted) {
        setState(() {
          _sendTextOk = res.ok;
          _sendTextResult = res.ok
              ? 'Sent ${text.length} chars'
              : (res.combinedOutput.isEmpty
                  ? 'Failed (exit ${res.exitCode})'
                  : res.combinedOutput);
          if (res.ok) {
            _sendTextController.clear();
          }
        });
      }
    } finally {
      if (mounted) {
        setState(() => _sendingText = false);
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
                subtitle: 'QEMU1 diagnostics, VNC screenshots, APK install '
                    '& ADB text injection.',
                badge: 'M2.3 Live',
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
              const SizedBox(height: 12),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const _CardIconBadge(icon: Icons.android_outlined),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Install APK (adb -s ${service.activeSerial} install -r)',
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _apkPathController,
                              decoration: InputDecoration(
                                isDense: true,
                                hintText: r'C:\path\to\app.apk',
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          OutlinedButton.icon(
                            onPressed: _installingApk ? null : _handleBrowseApk,
                            icon: const Icon(Icons.folder_open, size: 17),
                            label: const Text('Browse'),
                          ),
                          const SizedBox(width: 8),
                          FilledButton.icon(
                            onPressed: _installingApk ? null : _handleInstallApk,
                            icon: _installingApk
                                ? const SizedBox(
                                    width: 15,
                                    height: 15,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(Icons.install_mobile, size: 17),
                            label: const Text('Install'),
                          ),
                        ],
                      ),
                      if (_apkResult != null) ...[
                        const SizedBox(height: 8),
                        Text(
                          _apkResult!,
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontFamily: 'Consolas',
                            color: _apkOk
                                ? const Color(0xFF10B981)
                                : scheme.error,
                          ),
                        ),
                      ],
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
                          const _CardIconBadge(icon: Icons.text_fields),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Send Text (adb shell input text)',
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _sendTextController,
                              onSubmitted: (_) => unawaited(_handleSendText()),
                              decoration: InputDecoration(
                                isDense: true,
                                hintText: 'Type ASCII text to send to focused field…',
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          FilledButton.icon(
                            onPressed: _sendingText ? null : _handleSendText,
                            icon: const Icon(Icons.send, size: 17),
                            label: const Text('Send'),
                          ),
                        ],
                      ),
                      if (_sendTextResult != null) ...[
                        const SizedBox(height: 8),
                        Text(
                          _sendTextResult!,
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontFamily: 'Consolas',
                            color: _sendTextOk
                                ? const Color(0xFF10B981)
                                : scheme.error,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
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
            Flexible(
              child: Text(
                mount,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontSize: 13.5,
                  fontFamily: 'Consolas',
                  fontWeight: FontWeight.w600,
                  color: scheme.onSurface,
                ),
              ),
            ),
            const SizedBox(width: 6),
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: Text(
                  usage,
                  textAlign: TextAlign.right,
                  maxLines: 1,
                  softWrap: false,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontSize: 13,
                    color: scheme.onSurfaceVariant,
                    fontFamily: 'Consolas',
                  ),
                ),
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
        const SizedBox(width: 8),
        Flexible(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerRight,
            child: Text(
              value,
              textAlign: TextAlign.right,
              maxLines: 1,
              softWrap: false,
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: 12.5,
                fontFamily: 'Consolas',
                fontWeight: FontWeight.w600,
                color: scheme.onSurface,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
