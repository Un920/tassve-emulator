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
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                subtitle,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: scheme.primaryContainer,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(
            badge,
            style: theme.textTheme.labelSmall?.copyWith(
              color: scheme.onPrimaryContainer,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}

/// Tab 1: Dashboard (M2.3 preview placeholders + live emulator session card).
class DashboardTab extends StatelessWidget {
  const DashboardTab({
    super.key,
    required this.emulatorService,
  });

  final EmulatorProcessService emulatorService;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return ListenableBuilder(
      listenable: emulatorService,
      builder: (context, _) {
        final bootDuration = emulatorService.lastBootDuration;
        final bootText = bootDuration == null
            ? '39.2 s (M1.3 baseline)'
            : '${(bootDuration.inMilliseconds / 1000).toStringAsFixed(1)} s';

        return SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _TabHeader(
                title: 'Dashboard',
                subtitle: 'Live telemetry arrives in Milestone 2.3. '
                    'Showing verified M1.3 baseline caps.',
                badge: 'M2.3 Preview',
              ),
              const SizedBox(height: 20),
              // CPU Card
              _MetricPreviewCard(
                icon: Icons.memory,
                title: 'CPU Load',
                value: '9% idle',
                detail: 'Broadcom BCM21553 • ARMv6 + VFP @ 832 MHz '
                    '(no ARMv7, no NEON)',
                progress: 0.09,
                footer: 'Source: /proc/stat delta (M2.3 live sparkline)',
              ),
              const SizedBox(height: 14),
              // RAM Card with 270 MB budget note
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.developer_board, color: scheme.primary),
                          const SizedBox(width: 10),
                          Text(
                            'RAM Budget',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const Spacer(),
                          Text(
                            '126 MB PSS / 270 MB cap',
                            style: theme.textTheme.labelLarge?.copyWith(
                              color: scheme.primary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: LinearProgressIndicator(
                          value: 126 / 270,
                          minHeight: 8,
                          backgroundColor: scheme.surfaceContainerHighest,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: scheme.secondaryContainer.withValues(alpha: 0.45),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              Icons.info_outline,
                              size: 18,
                              color: scheme.onSecondaryContainer,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Real GT-S5570I hardware cap is 270 MB usable '
                                'RAM. Emulator 28.0.25 enforces a 340 MB floor '
                                '(341,560 kB), so reserve 70 MB as virtual GPU '
                                'headroom.',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: scheme.onSecondaryContainer,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),
              // Storage Card
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.storage_outlined, color: scheme.primary),
                          const SizedBox(width: 10),
                          Text(
                            'Storage Partitions',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      const _StorageRow(
                        mount: '/system',
                        usage: '161M / 775M',
                        fraction: 161 / 775,
                      ),
                      const SizedBox(height: 10),
                      const _StorageRow(
                        mount: '/data (~180M real cap)',
                        usage: '6M / 174M',
                        fraction: 6 / 174,
                      ),
                      const SizedBox(height: 10),
                      const _StorageRow(
                        mount: '/cache',
                        usage: '1M / 64M',
                        fraction: 1 / 64,
                      ),
                      const SizedBox(height: 10),
                      const _StorageRow(
                        mount: '/mnt/sdcard',
                        usage: '24K / 509M',
                        fraction: 0.01,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),
              // Live session card
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.hub_outlined, color: scheme.primary),
                          const SizedBox(width: 10),
                          Text(
                            'Active Session',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      _KeyValueLine(
                        label: 'State',
                        value: emulatorService.state.label,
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
                        label: 'Last Boot Time',
                        value: bootText,
                      ),
                      _KeyValueLine(
                        label: 'Repo Root',
                        value: emulatorService.paths.repoRoot,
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
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _TabHeader(
            title: 'Logcat',
            subtitle: 'Filtered live ADB logcat streaming lands in Milestone 2.3.',
            badge: 'M2.3 Preview',
          ),
          const SizedBox(height: 20),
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
          const SizedBox(height: 16),
          Card(
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerLowest,
                borderRadius: BorderRadius.circular(20),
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
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _TabHeader(
            title: 'Checkpoints',
            subtitle: 'Offline SHA256-verified AVD disk checkpoints '
                '(QEMU1 live snapshots are unsupported).',
            badge: 'M2.3 Preview',
          ),
          const SizedBox(height: 20),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.save_outlined, color: scheme.primary),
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
                          color: scheme.onSurfaceVariant,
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
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _TabHeader(
                title: 'Tools',
                subtitle: 'Live QEMU1 console diagnostics and upcoming M2.2/M2.3 '
                    'device utilities.',
                badge: 'M2.1 Live',
              ),
              const SizedBox(height: 20),
              // Working QEMU Console Ping / AVD Status card
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.terminal, color: scheme.primary),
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
                      const SizedBox(height: 12),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: scheme.surfaceContainerLowest,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: scheme.outlineVariant.withValues(alpha: 0.45),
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
              const SizedBox(height: 14),
              // Verified 6-button EV_KEY mapping
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.keyboard_outlined, color: scheme.primary),
                          const SizedBox(width: 10),
                          Text(
                            'Verified QEMU1 Hardware Keycodes (EV_SYN:0:0)',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: HardwareButton.values.map((button) {
                          return Chip(
                            avatar: const Icon(Icons.check_circle_outline, size: 16),
                            label: Text(
                              '${button.label}: ${button.evKeyName} '
                              '(API ${button.androidKeyCode})',
                              style: const TextStyle(
                                fontFamily: 'Consolas',
                                fontSize: 11.5,
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),
              // Upcoming M2.2 preview
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Row(
                    children: [
                      Icon(
                        Icons.screenshot_outlined,
                        color: scheme.onSurfaceVariant,
                      ),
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
                const SizedBox(height: 14),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Recent Control Plane Events',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 8),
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

class _MetricPreviewCard extends StatelessWidget {
  const _MetricPreviewCard({
    required this.icon,
    required this.title,
    required this.value,
    required this.detail,
    required this.progress,
    required this.footer,
  });

  final IconData icon;
  final String title;
  final String value;
  final String detail;
  final double progress;
  final String footer;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: scheme.primary),
                const SizedBox(width: 10),
                Text(
                  title,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const Spacer(),
                Text(
                  value,
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: scheme.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              detail,
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 8,
                backgroundColor: scheme.surfaceContainerHighest,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              footer,
              style: theme.textTheme.labelSmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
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
            Text(
              mount,
              style: theme.textTheme.bodySmall?.copyWith(
                fontFamily: 'Consolas',
                fontWeight: FontWeight.w600,
              ),
            ),
            const Spacer(),
            Text(
              usage,
              style: theme.textTheme.bodySmall?.copyWith(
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
            minHeight: 6,
            backgroundColor: scheme.surfaceContainerHighest,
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

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: theme.textTheme.bodySmall?.copyWith(
                fontFamily: 'Consolas',
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
