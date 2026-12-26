import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../services/emulator_process_service.dart';
import '../../services/qemu_console_client.dart';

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

/// Custom-painted radial arc gauge for CPU load and RAM budget cards.
class _RadialArcGauge extends StatelessWidget {
  const _RadialArcGauge({
    required this.value,
    required this.centerLabel,
    required this.centerSublabel,
    this.secondaryMarker,
    this.secondaryColor,
    this.size = 112,
  });

  final double value;
  final String centerLabel;
  final String centerSublabel;
  final double? secondaryMarker;
  final Color? secondaryColor;
  final double size;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final clamped = value.clamp(0.0, 1.0);

    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: clamped),
      duration: const Duration(milliseconds: 700),
      curve: Curves.easeOutCubic,
      builder: (context, animatedValue, _) {
        return SizedBox(
          width: size,
          height: size,
          child: CustomPaint(
            painter: _RadialArcGaugePainter(
              value: animatedValue,
              trackColor: scheme.primary.withValues(alpha: 0.14),
              activeColor: scheme.primary,
              glowColor: scheme.primary.withValues(alpha: 0.35),
              secondaryMarker: secondaryMarker,
              secondaryColor: secondaryColor ?? scheme.tertiary,
            ),
            child: Center(
              child: Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      centerLabel,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: scheme.onSurface,
                        height: 1.05,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      centerSublabel,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                        fontSize: 10,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _RadialArcGaugePainter extends CustomPainter {
  const _RadialArcGaugePainter({
    required this.value,
    required this.trackColor,
    required this.activeColor,
    required this.glowColor,
    this.secondaryMarker,
    required this.secondaryColor,
  });

  final double value;
  final Color trackColor;
  final Color activeColor;
  final Color glowColor;
  final double? secondaryMarker;
  final Color secondaryColor;

  static const double _startAngle = math.pi * 0.78;
  static const double _sweepTotal = math.pi * 1.44;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final strokeWidth = size.width * 0.095;
    final radius = (math.min(size.width, size.height) - strokeWidth) / 2 - 2;
    final rect = Rect.fromCircle(center: center, radius: radius);

    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, _startAngle, _sweepTotal, false, trackPaint);

    final marker = secondaryMarker;
    if (marker != null) {
      final mStart = _startAngle + (_sweepTotal * marker.clamp(0.0, 1.0));
      final mSweep = _sweepTotal * (1.0 - marker.clamp(0.0, 1.0));
      final reservePaint = Paint()
        ..color = secondaryColor.withValues(alpha: 0.42)
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round;
      canvas.drawArc(rect, mStart, mSweep, false, reservePaint);

      final tickInner = Offset(
        center.dx + (radius - strokeWidth * 0.72) * math.cos(mStart),
        center.dy + (radius - strokeWidth * 0.72) * math.sin(mStart),
      );
      final tickOuter = Offset(
        center.dx + (radius + strokeWidth * 0.72) * math.cos(mStart),
        center.dy + (radius + strokeWidth * 0.72) * math.sin(mStart),
      );
      final tickPaint = Paint()
        ..color = secondaryColor
        ..strokeWidth = 2.0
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
      canvas.drawArc(rect, _startAngle, _sweepTotal * value, false, glowPaint);

      final activePaint = Paint()
        ..color = activeColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round;
      canvas.drawArc(rect, _startAngle, _sweepTotal * value, false, activePaint);
    }
  }

  @override
  bool shouldRepaint(covariant _RadialArcGaugePainter oldDelegate) {
    return oldDelegate.value != value ||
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
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.75),
        borderRadius: BorderRadius.circular(7),
        border: Border.all(
          color: scheme.primary.withValues(alpha: 0.22),
        ),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10,
          fontFamily: 'Consolas',
          fontWeight: FontWeight.w600,
          color: scheme.onSurface,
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
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerLowest.withValues(alpha: 0.75),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: scheme.outlineVariant.withValues(alpha: 0.35),
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: dotColor,
              ),
            ),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                '$label $value',
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  fontFamily: 'Consolas',
                  fontSize: 10,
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
                      flex: 56,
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
                      flex: 44,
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
            const SizedBox(height: 6),
            const Expanded(
              child: Center(
                child: _RadialArcGauge(
                  value: 0.09,
                  centerLabel: '9%',
                  centerSublabel: 'busy • 91% idle',
                  size: 110,
                ),
              ),
            ),
            const Wrap(
              spacing: 5,
              runSpacing: 5,
              children: [
                _SpecChip('BCM21553'),
                _SpecChip('ARMv6'),
                _SpecChip('1 Core'),
                _SpecChip('832 MHz'),
              ],
            ),
            const SizedBox(height: 8),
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
            const SizedBox(height: 8),
            // Reserved mini sparkline strip for M2.3
            Container(
              height: 22,
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerLowest.withValues(alpha: 0.8),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: scheme.primary.withValues(alpha: 0.2),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.show_chart,
                    size: 13,
                    color: scheme.primary.withValues(alpha: 0.8),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'M2.3 /proc/stat sparkline',
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontFamily: 'Consolas',
                        fontSize: 10,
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
            const SizedBox(height: 6),
            const Expanded(
              child: Center(
                child: _RadialArcGauge(
                  value: 126 / 340,
                  centerLabel: '126 MB',
                  centerSublabel: 'PSS / 270 cap',
                  secondaryMarker: 270 / 340,
                  secondaryColor: amberReserve,
                  size: 110,
                ),
              ),
            ),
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
            const SizedBox(height: 8),
            Container(
              height: 44,
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: amberReserve.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: amberReserve.withValues(alpha: 0.35),
                ),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.info_outline,
                    size: 14,
                    color: amberReserve,
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      '70 MB marker = QEMU1 340 MB floor vs 270 MB '
                      'GT-S5570I real hardware cap.',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontSize: 10,
                        color: scheme.onSurface,
                        height: 1.25,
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
        padding: const EdgeInsets.all(14),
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
                    usage: '161M / 775M',
                    fraction: 161 / 775,
                  ),
                  _StorageRow(
                    mount: '/data (~180M cap)',
                    usage: '6M / 174M',
                    fraction: 6 / 174,
                  ),
                  _StorageRow(
                    mount: '/cache',
                    usage: '1M / 64M',
                    fraction: 1 / 64,
                  ),
                  _StorageRow(
                    mount: '/mnt/sdcard',
                    usage: '24K / 509M',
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bootDuration = emulatorService.lastBootDuration;
    final bootText = bootDuration == null
        ? '39.2 s (M1.3)'
        : '${(bootDuration.inMilliseconds / 1000).toStringAsFixed(1)} s';

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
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
                  _KeyValueLine(
                    label: 'State',
                    value: emulatorService.state.label,
                    highlight: true,
                  ),
                  _KeyValueLine(
                    label: 'ADB Serial',
                    value: emulatorService.activeSerial,
                  ),
                  _KeyValueLine(
                    label: 'QEMU Console',
                    value: '127.0.0.1:${emulatorService.consolePort} '
                        '(${emulatorService.isConsoleReachable ? 'Online' : 'Idle'})',
                  ),
                  _KeyValueLine(
                    label: 'Last Boot',
                    value: bootText,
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
                subtitle: 'Live QEMU1 console diagnostics and upcoming M2.2/M2.3 '
                    'device utilities.',
                badge: 'M2.1 Live',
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
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Row(
                    children: [
                      const _CardIconBadge(icon: Icons.screenshot_outlined),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '1-Click Screenshot & Touch Input (M2.2 Preview)',
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Live RGB565 /dev/graphics/fb0 streaming and '
                              'click/drag touch injection arrive next in M2.2.',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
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
          children: [
            Flexible(
              child: Text(
                mount,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  fontFamily: 'Consolas',
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              usage,
              style: theme.textTheme.labelSmall?.copyWith(
                color: scheme.onSurfaceVariant,
                fontFamily: 'Consolas',
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(
            value: fraction,
            minHeight: 7,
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
    this.highlight = false,
  });

  final String label;
  final String value;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Row(
      children: [
        SizedBox(
          width: 96,
          child: Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ),
        Expanded(
          child: Text(
            value,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelSmall?.copyWith(
              fontFamily: 'Consolas',
              fontWeight: FontWeight.w600,
              color: highlight ? scheme.primary : scheme.onSurface,
            ),
          ),
        ),
      ],
    );
  }
}
