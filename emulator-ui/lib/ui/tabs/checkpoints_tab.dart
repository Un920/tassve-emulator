import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../services/checkpoint_service.dart';
import '../../services/emulator_process_service.dart';

/// Tab 3: Offline SHA256-verified AVD checkpoint manager wired to
/// `scripts\checkpoint_avd.ps1`.
class CheckpointsTab extends StatefulWidget {
  const CheckpointsTab({
    super.key,
    required this.emulatorService,
  });

  final EmulatorProcessService emulatorService;

  @override
  State<CheckpointsTab> createState() => _CheckpointsTabState();
}

class _CheckpointsTabState extends State<CheckpointsTab> {
  @override
  void initState() {
    super.initState();
    unawaited(widget.emulatorService.checkpointService.refresh());
  }

  Future<void> _stopIfRunning() async {
    final svc = widget.emulatorService;
    if (svc.state == EmulatorState.running ||
        svc.state == EmulatorState.booting ||
        svc.state == EmulatorState.starting) {
      await svc.stop();
    }
  }

  Future<void> _showSaveDialog() async {
    final controller = TextEditingController();
    final isRunning = widget.emulatorService.state == EmulatorState.running ||
        widget.emulatorService.state == EmulatorState.booting ||
        widget.emulatorService.state == EmulatorState.starting;
    var overwrite = false;
    String? validationError;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('Save Checkpoint'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: controller,
                    autofocus: true,
                    decoration: InputDecoration(
                      labelText: 'Checkpoint name',
                      hintText: 'e.g. m2_clean_tuned',
                      errorText: validationError,
                      border: const OutlineInputBorder(),
                    ),
                    onChanged: (v) {
                      setDialogState(() {
                        validationError = CheckpointValidator.validateName(v);
                      });
                    },
                  ),
                  const SizedBox(height: 8),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    value: overwrite,
                    onChanged: (v) =>
                        setDialogState(() => overwrite = v ?? false),
                    title: const Text('Overwrite if name already exists'),
                  ),
                  if (isRunning) ...[
                    const SizedBox(height: 6),
                    Text(
                      'Note: The emulator will be stopped cleanly before '
                      'copying userdata-qemu.img and cache.img.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: const Color(0xFFF59E0B),
                          ),
                    ),
                  ],
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(false),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () {
                    final err = CheckpointValidator.validateName(controller.text);
                    if (err != null) {
                      setDialogState(() => validationError = err);
                      return;
                    }
                    Navigator.of(dialogContext).pop(true);
                  },
                  child: const Text('Save'),
                ),
              ],
            );
          },
        );
      },
    );

    if (confirmed != true || !mounted) {
      controller.dispose();
      return;
    }

    final name = controller.text.trim();
    controller.dispose();

    final res = await widget.emulatorService.checkpointService.saveCheckpoint(
      name,
      force: overwrite,
      stopEmulatorIfNeeded: isRunning ? _stopIfRunning : null,
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(
            res.ok
                ? 'Saved checkpoint "$name"'
                : 'Save failed: ${res.errorMessage}',
          ),
        ),
      );
  }

  Future<void> _showRestoreDialog(CheckpointInfo info) async {
    var rebootAfter = true;
    final isRunning = widget.emulatorService.state == EmulatorState.running ||
        widget.emulatorService.state == EmulatorState.booting ||
        widget.emulatorService.state == EmulatorState.starting;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: Text('Restore "${info.name}"?'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Current userdata-qemu.img and cache.img will be replaced '
                    'after SHA256 verification.',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  if (isRunning) ...[
                    const SizedBox(height: 8),
                    Text(
                      'The running emulator will be stopped cleanly first.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: const Color(0xFFF59E0B),
                          ),
                    ),
                  ],
                  const SizedBox(height: 8),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    value: rebootAfter,
                    onChanged: (v) =>
                        setDialogState(() => rebootAfter = v ?? true),
                    title: const Text('Reboot emulator after restore'),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(false),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () => Navigator.of(dialogContext).pop(true),
                  child: const Text('Restore'),
                ),
              ],
            );
          },
        );
      },
    );

    if (confirmed != true || !mounted) return;
    final res = await widget.emulatorService.checkpointService.restoreCheckpoint(
      info.name,
      stopEmulatorIfNeeded: isRunning ? _stopIfRunning : null,
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(
            res.ok
                ? 'Restored checkpoint "${info.name}"'
                : 'Restore failed: ${res.errorMessage}',
          ),
        ),
      );
    if (res.ok && rebootAfter) {
      unawaited(widget.emulatorService.start());
    }
  }

  Future<void> _confirmDelete(CheckpointInfo info) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Delete "${info.name}"?'),
        content: Text(
          'This permanently deletes ${info.sizeLabel} from '
          '..\\artifacts\\checkpoints\\${info.name}.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final res =
        await widget.emulatorService.checkpointService.deleteCheckpoint(info.name);
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(
            res.ok
                ? 'Deleted checkpoint "${info.name}"'
                : 'Delete failed: ${res.errorMessage}',
          ),
        ),
      );
  }

  String _formatDate(DateTime dt) {
    final l = dt.toLocal();
    final y = l.year.toString().padLeft(4, '0');
    final mo = l.month.toString().padLeft(2, '0');
    final d = l.day.toString().padLeft(2, '0');
    final h = l.hour.toString().padLeft(2, '0');
    final mi = l.minute.toString().padLeft(2, '0');
    return '$y-$mo-$d $h:$mi';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final cpService = widget.emulatorService.checkpointService;

    return ListenableBuilder(
      listenable: cpService,
      builder: (context, _) {
        final items = cpService.checkpoints;
        return SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Checkpoints',
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Offline SHA256-verified AVD disk checkpoints '
                          '(QEMU1 live snapshots are unsupported).',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.outlined(
                    tooltip: 'Refresh checkpoints',
                    onPressed: cpService.isBusy
                        ? null
                        : () => unawaited(cpService.refresh()),
                    icon: const Icon(Icons.refresh, size: 18),
                  ),
                  const SizedBox(width: 6),
                  FilledButton.icon(
                    onPressed: cpService.isBusy ? null : _showSaveDialog,
                    icon: const Icon(Icons.add_circle_outline, size: 18),
                    label: const Text('Save Checkpoint'),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              if (cpService.isBusy && cpService.operationSummary != null) ...[
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      children: [
                        const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            cpService.operationSummary!,
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontFamily: 'Consolas',
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              if (items.isEmpty)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Text(
                      'No checkpoints found in ${widget.emulatorService.paths.checkpointsDir}.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                )
              else
                for (final info in items) ...[
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 30,
                                height: 30,
                                decoration: BoxDecoration(
                                  color: scheme.primary.withValues(alpha: 0.16),
                                  borderRadius: BorderRadius.circular(9),
                                  border: Border.all(
                                    color: scheme.primary.withValues(alpha: 0.35),
                                  ),
                                ),
                                child: Icon(
                                  info.isProtected
                                      ? Icons.verified_user_outlined
                                      : Icons.save_outlined,
                                  size: 16,
                                  color: scheme.primary,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Text(
                                          info.name,
                                          style: theme.textTheme.titleMedium
                                              ?.copyWith(
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        if (info.isProtected) ...[
                                          const SizedBox(width: 8),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 7,
                                              vertical: 2,
                                            ),
                                            decoration: BoxDecoration(
                                              color: scheme.primary
                                                  .withValues(alpha: 0.14),
                                              borderRadius:
                                                  BorderRadius.circular(10),
                                            ),
                                            child: Text(
                                              'Protected',
                                              style: theme.textTheme.labelSmall
                                                  ?.copyWith(
                                                color: scheme.primary,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                    Text(
                                      '${info.sizeLabel} • Modified ${_formatDate(info.lastModified)}',
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                        color: scheme.onSurfaceVariant,
                                        fontFamily: 'Consolas',
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              _ManifestBadge(info: info),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              OutlinedButton.icon(
                                onPressed: cpService.isBusy || info.isProtected
                                    ? null
                                    : () => unawaited(_confirmDelete(info)),
                                icon: const Icon(
                                  Icons.delete_outline,
                                  size: 16,
                                ),
                                label: const Text('Delete'),
                                style: OutlinedButton.styleFrom(
                                  visualDensity: VisualDensity.compact,
                                ),
                              ),
                              const SizedBox(width: 8),
                              FilledButton.tonalIcon(
                                onPressed: cpService.isBusy
                                    ? null
                                    : () => unawaited(_showRestoreDialog(info)),
                                icon: const Icon(
                                  Icons.restore,
                                  size: 16,
                                ),
                                label: const Text('Restore'),
                                style: FilledButton.styleFrom(
                                  visualDensity: VisualDensity.compact,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
              if (cpService.operationLog.isNotEmpty) ...[
                const SizedBox(height: 6),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Operation Log',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 6),
                        for (final line in cpService.operationLog.take(8))
                          Text(
                            line,
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontFamily: 'Consolas',
                              color: scheme.onSurfaceVariant,
                              height: 1.4,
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

class _ManifestBadge extends StatelessWidget {
  const _ManifestBadge({required this.info});

  final CheckpointInfo info;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ok = info.manifestValid;
    final color = ok ? const Color(0xFF10B981) : const Color(0xFFF59E0B);
    final label = ok
        ? 'SHA256 Verified'
        : (info.hasManifest ? 'Manifest Issue' : 'No Manifest');

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Text(
        label,
        style: theme.textTheme.labelSmall?.copyWith(
          color: color,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
