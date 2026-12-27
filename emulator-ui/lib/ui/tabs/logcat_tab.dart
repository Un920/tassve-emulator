import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../services/emulator_process_service.dart';
import '../../services/logcat_service.dart';
import '../../services/screenshot_service.dart';

/// Tab 2: Live filterable `adb -s <serial> logcat -v threadtime` viewer.
class LogcatTab extends StatefulWidget {
  const LogcatTab({
    super.key,
    required this.emulatorService,
  });

  final EmulatorProcessService emulatorService;

  @override
  State<LogcatTab> createState() => _LogcatTabState();
}

class _LogcatTabState extends State<LogcatTab> {
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  LogcatLevel _minLevel = LogcatLevel.verbose;
  bool _autoScroll = true;
  int _lastSeenEntryCount = 0;

  @override
  void dispose() {
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Color _levelColor(BuildContext context, LogcatLevel level) {
    final scheme = Theme.of(context).colorScheme;
    switch (level) {
      case LogcatLevel.verbose:
        return scheme.outline;
      case LogcatLevel.debug:
        return scheme.onSurfaceVariant.withValues(alpha: 0.85);
      case LogcatLevel.info:
        return scheme.onSurface;
      case LogcatLevel.warn:
        return const Color(0xFFF59E0B);
      case LogcatLevel.error:
      case LogcatLevel.fatal:
        return scheme.error;
    }
  }

  Future<void> _handleExport(List<LogcatEntry> visibleEntries) async {
    try {
      final file = await widget.emulatorService.logcatService.exportLogs(
        widget.emulatorService.paths.logsDir,
        entries: visibleEntries,
      );
      if (!mounted) return;
      final name = file.path.split(Platform.pathSeparator).last;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text('Exported ${visibleEntries.length} lines to $name'),
            action: SnackBarAction(
              label: 'Open Folder',
              onPressed: () {
                unawaited(
                  ScreenshotService.openFolderInExplorer(
                    widget.emulatorService.paths.logsDir,
                  ),
                );
              },
            ),
          ),
        );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text('Export failed: $error'),
          ),
        );
    }
  }

  Future<void> _copyLine(LogcatEntry entry) async {
    await Clipboard.setData(ClipboardData(text: entry.rawLine));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          behavior: SnackBarBehavior.floating,
          duration: Duration(milliseconds: 1200),
          content: Text('Copied log line'),
        ),
      );
  }

  void _scheduleAutoScroll(int filteredLength) {
    if (!_autoScroll || filteredLength == _lastSeenEntryCount) return;
    _lastSeenEntryCount = filteredLength;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_autoScroll || !_scrollController.hasClients) return;
      _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final logcat = widget.emulatorService.logcatService;

    return ListenableBuilder(
      listenable: logcat,
      builder: (context, _) {
        final filtered = LogcatParser.filterEntries(
          logcat.entries,
          minLevel: _minLevel,
          query: _searchController.text,
        );
        _scheduleAutoScroll(filtered.length);

        final badgeText = logcat.isPaused
            ? 'Paused • ${logcat.entryCount}'
            : (logcat.isStreaming
                ? 'Live • ${logcat.entryCount}'
                : 'Offline');
        final badgeColor = logcat.isPaused
            ? const Color(0xFFF59E0B)
            : (logcat.isStreaming ? const Color(0xFF10B981) : scheme.outline);

        return Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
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
                          'Logcat',
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Persistent threadtime stream (max ${logcat.maxEntries} lines • click row to copy)',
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
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: badgeColor.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: badgeColor.withValues(alpha: 0.45),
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
                            color: badgeColor,
                          ),
                        ),
                        const SizedBox(width: 5),
                        Text(
                          badgeText,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: badgeColor,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              // Filter & controls bar
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SegmentedButton<LogcatLevel>(
                    showSelectedIcon: false,
                    style: const ButtonStyle(
                      visualDensity: VisualDensity.compact,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    segments: const [
                      ButtonSegment(value: LogcatLevel.verbose, label: Text('V')),
                      ButtonSegment(value: LogcatLevel.debug, label: Text('D')),
                      ButtonSegment(value: LogcatLevel.info, label: Text('I')),
                      ButtonSegment(value: LogcatLevel.warn, label: Text('W')),
                      ButtonSegment(value: LogcatLevel.error, label: Text('E')),
                    ],
                    selected: <LogcatLevel>{_minLevel},
                    onSelectionChanged: (sel) {
                      setState(() => _minLevel = sel.first);
                    },
                  ),
                  IconButton.filledTonal(
                    tooltip: logcat.isPaused ? 'Resume stream' : 'Pause stream',
                    onPressed: logcat.togglePause,
                    icon: Icon(
                      logcat.isPaused ? Icons.play_arrow : Icons.pause,
                      size: 18,
                    ),
                    visualDensity: VisualDensity.compact,
                  ),
                  FilterChip(
                    label: const Text('Auto-scroll'),
                    selected: _autoScroll,
                    visualDensity: VisualDensity.compact,
                    onSelected: (v) => setState(() => _autoScroll = v),
                  ),
                  IconButton.outlined(
                    tooltip: 'Clear view',
                    onPressed: logcat.clearView,
                    icon: const Icon(Icons.cleaning_services_outlined, size: 17),
                    visualDensity: VisualDensity.compact,
                  ),
                  IconButton.outlined(
                    tooltip: 'Clear device buffer (logcat -c)',
                    onPressed: logcat.isStreaming
                        ? () => unawaited(logcat.clearDeviceBuffer())
                        : null,
                    icon: const Icon(Icons.delete_sweep_outlined, size: 17),
                    visualDensity: VisualDensity.compact,
                  ),
                  OutlinedButton.icon(
                    onPressed: filtered.isNotEmpty
                        ? () => unawaited(_handleExport(filtered))
                        : null,
                    icon: const Icon(Icons.download_outlined, size: 16),
                    label: const Text('Export'),
                    style: OutlinedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _searchController,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  isDense: true,
                  hintText: 'Filter by tag, keyword, or PID...',
                  prefixIcon: const Icon(Icons.search, size: 18),
                  suffixIcon: _searchController.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.close, size: 16),
                          onPressed: () {
                            _searchController.clear();
                            setState(() {});
                          },
                        )
                      : null,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Expanded(
                child: Card(
                  clipBehavior: Clip.antiAlias,
                  child: Container(
                    color: scheme.surfaceContainerLowest,
                    width: double.infinity,
                    child: filtered.isEmpty
                        ? Center(
                            child: Text(
                              logcat.isStreaming
                                  ? 'No log entries match the current filter.'
                                  : 'Boot the emulator to start live logcat streaming.',
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontFamily: 'Consolas',
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          )
                        : ListView.builder(
                            controller: _scrollController,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            itemCount: filtered.length,
                            itemBuilder: (context, index) {
                              final entry = filtered[index];
                              final color = _levelColor(context, entry.level);
                              final text = entry.timestamp.isNotEmpty
                                  ? '${entry.timestamp} ${entry.level.code}/${entry.tag}(${entry.pid}): ${entry.message}'
                                  : entry.rawLine;
                              return InkWell(
                                onTap: () => unawaited(_copyLine(entry)),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 1.5,
                                    horizontal: 4,
                                  ),
                                  child: Text(
                                    text,
                                    style: TextStyle(
                                      fontFamily: 'Consolas',
                                      fontSize: 11.2,
                                      height: 1.32,
                                      color: color,
                                    ),
                                  ),
                                ),
                              );
                            },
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
