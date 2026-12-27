import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../services/checkpoint_service.dart';
import '../../services/emulator_process_service.dart';
import '../../services/slot_service.dart';

/// Tab 3: Multi-ROM slot switcher/cloner plus offline SHA256-verified AVD
/// checkpoint manager scoped strictly to the active slot.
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
    unawaited(widget.emulatorService.slotService.refreshDiskUsage());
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

  void _showSnack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(message),
        ),
      );
  }

  Future<void> _handleSwitchSlot(RomSlot slot) async {
    final res = await widget.emulatorService.slotService.switchSlot(slot.id);
    _showSnack(res.message);
  }

  Future<void> _showCloneDialog(RomSlot source) async {
    final nameController = TextEditingController(text: '${source.name} Clone');
    final idController = TextEditingController(
      text: SlotIdValidator.sanitizeId('${source.avdName}_mod1'),
    );
    var idEditedManually = false;
    String? idError = SlotIdValidator.validateId(idController.text);
    String? nameError;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: Text('Clone "${source.name}"'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Copies ${source.avdName}.ini and ${source.avdName}.avd\\ '
                    '(excluding lock files) into a new independent ROM slot.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: nameController,
                    autofocus: true,
                    decoration: InputDecoration(
                      labelText: 'New slot display name',
                      hintText: 'e.g. CM9 Modded v1',
                      errorText: nameError,
                      border: const OutlineInputBorder(),
                    ),
                    onChanged: (v) {
                      setDialogState(() {
                        nameError =
                            v.trim().isEmpty ? 'Name cannot be empty.' : null;
                        if (!idEditedManually) {
                          idController.text = SlotIdValidator.sanitizeId(v);
                          idError =
                              SlotIdValidator.validateId(idController.text);
                        }
                      });
                    },
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: idController,
                    decoration: InputDecoration(
                      labelText: 'Safe AVD / slot ID',
                      hintText: 'e.g. tassve_ics_mod1',
                      errorText: idError,
                      border: const OutlineInputBorder(),
                    ),
                    onChanged: (v) {
                      idEditedManually = true;
                      setDialogState(() {
                        idError = SlotIdValidator.validateId(v);
                      });
                    },
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(false),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () {
                    final nErr = nameController.text.trim().isEmpty
                        ? 'Name cannot be empty.'
                        : null;
                    final iErr = SlotIdValidator.validateId(idController.text);
                    if (nErr != null || iErr != null) {
                      setDialogState(() {
                        nameError = nErr;
                        idError = iErr;
                      });
                      return;
                    }
                    Navigator.of(dialogContext).pop(true);
                  },
                  child: const Text('Clone Slot'),
                ),
              ],
            );
          },
        );
      },
    );

    final newName = nameController.text.trim();
    final newId = idController.text.trim();
    nameController.dispose();
    idController.dispose();

    if (confirmed != true || !mounted) return;
    final res = await widget.emulatorService.slotService.cloneSlot(
      sourceId: source.id,
      newId: newId,
      newName: newName,
    );
    _showSnack(res.message);
  }

  Future<void> _confirmDeleteSlot(RomSlot slot) async {
    final sizeLabel = SlotService.formatSizeMb(
      widget.emulatorService.slotService.slotDiskBytes[slot.id],
    );
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Delete slot "${slot.name}"?'),
        content: Text(
          'This permanently deletes ${slot.avdName}.ini and '
          '${slot.avdName}.avd\\ ($sizeLabel) from ..\\artifacts\\avd\\.',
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
    final res = await widget.emulatorService.slotService.deleteSlot(slot.id);
    _showSnack(res.message);
  }

  Future<void> _showSaveDialog() async {
    final controller = TextEditingController();
    final activeSlot = widget.emulatorService.slotService.activeSlot;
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
              title: Text('Save Checkpoint (${activeSlot.shortBadge})'),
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
    _showSnack(
      res.ok ? 'Saved checkpoint "$name"' : 'Save failed: ${res.errorMessage}',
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
    _showSnack(
      res.ok
          ? 'Restored checkpoint "${info.name}"'
          : 'Restore failed: ${res.errorMessage}',
    );
    if (res.ok && rebootAfter) {
      unawaited(widget.emulatorService.start());
    }
  }

  Future<void> _confirmDelete(CheckpointInfo info) async {
    final activeAvd = widget.emulatorService.checkpointService.activeAvdName;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Delete "${info.name}"?'),
        content: Text(
          'This permanently deletes ${info.sizeLabel} from '
          '..\\artifacts\\checkpoints\\$activeAvd\\${info.name}.',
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
    _showSnack(
      res.ok
          ? 'Deleted checkpoint "${info.name}"'
          : 'Delete failed: ${res.errorMessage}',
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
    final emuService = widget.emulatorService;
    final slotService = emuService.slotService;
    final cpService = emuService.checkpointService;
    final merged = Listenable.merge(<Listenable>[
      emuService,
      slotService,
      cpService,
    ]);

    return ListenableBuilder(
      listenable: merged,
      builder: (context, _) {
        final isStopped = emuService.state == EmulatorState.stopped;
        final activeSlot = slotService.activeSlot;
        final slots = slotService.slots;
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
                          'Slots & Checkpoints',
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Switch or clone isolated ROM slots and manage '
                          'per-slot SHA256 disk checkpoints.',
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
                    tooltip: 'Refresh slots & checkpoints',
                    onPressed: cpService.isBusy || slotService.isBusy
                        ? null
                        : () {
                            unawaited(slotService.refreshDiskUsage());
                            unawaited(cpService.refresh());
                          },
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
              // ROM Slots Section
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 28,
                            height: 28,
                            decoration: BoxDecoration(
                              color: scheme.primary.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(9),
                              border: Border.all(
                                color: scheme.primary.withValues(alpha: 0.35),
                              ),
                            ),
                            child: Icon(
                              Icons.layers_outlined,
                              size: 16,
                              color: scheme.primary,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'ROM Slots',
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const Spacer(),
                          if (!isStopped)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF59E0B)
                                    .withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: const Color(0xFFF59E0B)
                                      .withValues(alpha: 0.45),
                                ),
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.lock_outline,
                                    size: 12,
                                    color: Color(0xFFF59E0B),
                                  ),
                                  SizedBox(width: 4),
                                  Text(
                                    'Stop emulator to switch',
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w700,
                                      color: Color(0xFFF59E0B),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                      if (slotService.isBusy &&
                          slotService.operationSummary != null) ...[
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            const SizedBox(
                              width: 15,
                              height: 15,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                slotService.operationSummary!,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontFamily: 'Consolas',
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 10),
                      for (var i = 0; i < slots.length; i++) ...[
                        if (i > 0)
                          Divider(
                            height: 16,
                            color: scheme.outlineVariant.withValues(alpha: 0.35),
                          ),
                        _RomSlotRow(
                          slot: slots[i],
                          isActive: slots[i].id == activeSlot.id,
                          isStopped: isStopped,
                          isBusy: slotService.isBusy,
                          diskSizeLabel: SlotService.formatSizeMb(
                            slotService.slotDiskBytes[slots[i].id],
                          ),
                          onSwitch: () => unawaited(_handleSwitchSlot(slots[i])),
                          onClone: () => unawaited(_showCloneDialog(slots[i])),
                          onDelete: () =>
                              unawaited(_confirmDeleteSlot(slots[i])),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Text(
                    'Checkpoints',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: scheme.primary.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      activeSlot.avdName,
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontFamily: 'Consolas',
                        color: scheme.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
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
                      'No checkpoints found in ${cpService.activeCheckpointsDir}.',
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

class _RomSlotRow extends StatelessWidget {
  const _RomSlotRow({
    required this.slot,
    required this.isActive,
    required this.isStopped,
    required this.isBusy,
    required this.diskSizeLabel,
    required this.onSwitch,
    required this.onClone,
    required this.onDelete,
  });

  final RomSlot slot;
  final bool isActive;
  final bool isStopped;
  final bool isBusy;
  final String diskSizeLabel;
  final VoidCallback onSwitch;
  final VoidCallback onClone;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final canSwitch = isStopped && !isBusy && !isActive;
    final canClone = isStopped && !isBusy;
    final canDelete = isStopped && !isBusy && !slot.isBaseline && !isActive;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Wrap(
                spacing: 6,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    slot.name,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (isActive)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF10B981).withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: const Color(0xFF10B981).withValues(alpha: 0.45),
                        ),
                      ),
                      child: const Text(
                        'Active',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF10B981),
                        ),
                      ),
                    ),
                  if (slot.isBaseline)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: scheme.primary.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        'Baseline',
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontSize: 10.5,
                          color: scheme.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Text(
              diskSizeLabel,
              style: theme.textTheme.labelSmall?.copyWith(
                fontFamily: 'Consolas',
                color: scheme.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        const SizedBox(height: 3),
        Text(
          '${slot.androidApiBadge} • ${slot.targetRom} • ${slot.avdName}',
          style: theme.textTheme.bodySmall?.copyWith(
            fontFamily: 'Consolas',
            fontSize: 11.5,
            color: scheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          alignment: WrapAlignment.end,
          children: [
            Tooltip(
              message: !isStopped
                  ? 'Stop emulator to switch ROM slots'
                  : (isActive ? 'Currently active slot' : 'Switch to ${slot.name}'),
              child: FilledButton.tonalIcon(
                onPressed: canSwitch ? onSwitch : null,
                icon: Icon(
                  isActive ? Icons.check : Icons.swap_horiz,
                  size: 16,
                ),
                label: Text(isActive ? 'Active' : 'Switch'),
                style: FilledButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                ),
              ),
            ),
            OutlinedButton.icon(
              onPressed: canClone ? onClone : null,
              icon: const Icon(Icons.content_copy, size: 15),
              label: const Text('Clone'),
              style: OutlinedButton.styleFrom(
                visualDensity: VisualDensity.compact,
              ),
            ),
            OutlinedButton.icon(
              onPressed: canDelete ? onDelete : null,
              icon: const Icon(Icons.delete_outline, size: 16),
              label: const Text('Delete'),
              style: OutlinedButton.styleFrom(
                visualDensity: VisualDensity.compact,
              ),
            ),
          ],
        ),
      ],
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
