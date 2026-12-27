import 'package:material_ui/material_ui.dart';

import '../services/emulator_process_service.dart';
import '../theme/theme_controller.dart';
import 'tabs/logcat_tab.dart';
import 'tabs/workspace_tabs.dart';
import 'widgets/phone_stage.dart';
import 'widgets/theme_changer_panel.dart';

/// Main Material 3 desktop shell:
/// NavigationRail | Always-pinned Display Stage | Animated Workspace Pane.
class WorkbenchShell extends StatefulWidget {
  const WorkbenchShell({
    super.key,
    required this.themeController,
    required this.emulatorService,
  });

  final ThemeController themeController;
  final EmulatorProcessService emulatorService;

  @override
  State<WorkbenchShell> createState() => _WorkbenchShellState();
}

class _WorkbenchShellState extends State<WorkbenchShell> {
  int _selectedIndex = 0;

  Widget _buildActiveTab() {
    switch (_selectedIndex) {
      case 0:
        return DashboardTab(
          key: const ValueKey<int>(0),
          emulatorService: widget.emulatorService,
        );
      case 1:
        return LogcatTab(
          key: const ValueKey<int>(1),
          emulatorService: widget.emulatorService,
        );
      case 2:
      default:
        return ToolsTab(
          key: const ValueKey<int>(2),
          emulatorService: widget.emulatorService,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return ListenableBuilder(
      listenable: widget.themeController,
      builder: (context, _) {
        final ctrl = widget.themeController;
        return Scaffold(
          body: Row(
            children: [
              NavigationRail(
                selectedIndex: _selectedIndex,
                onDestinationSelected: (index) {
                  if (_selectedIndex == index) return;
                  setState(() => _selectedIndex = index);
                },
                labelType: NavigationRailLabelType.all,
                minWidth: 82,
                leading: Padding(
                  padding: const EdgeInsets.only(top: 12, bottom: 16),
                  child: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: scheme.primaryContainer,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(
                      Icons.phone_android,
                      color: scheme.onPrimaryContainer,
                      size: 22,
                    ),
                  ),
                ),
                destinations: const [
                  NavigationRailDestination(
                    icon: Icon(Icons.dashboard_outlined),
                    selectedIcon: Icon(Icons.dashboard),
                    label: Text('Dashboard'),
                  ),
                  NavigationRailDestination(
                    icon: Icon(Icons.article_outlined),
                    selectedIcon: Icon(Icons.article),
                    label: Text('Logcat'),
                  ),
                  NavigationRailDestination(
                    icon: Icon(Icons.build_outlined),
                    selectedIcon: Icon(Icons.build),
                    label: Text('Tools'),
                  ),
                ],
                trailing: Expanded(
                  child: Align(
                    alignment: Alignment.bottomCenter,
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: Tooltip(
                        message: 'Theme & Accent (${ctrl.seedHex})',
                        child: IconButton.filledTonal(
                          onPressed: () => showThemeChangerDialog(
                            context,
                            controller: ctrl,
                          ),
                          icon: const Icon(Icons.palette_outlined),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              VerticalDivider(
                width: 1,
                thickness: 1,
                color: scheme.outlineVariant.withValues(alpha: 0.35),
              ),
              // Always-pinned Left Display Stage
              Flexible(
                flex: 5,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minWidth: 380, maxWidth: 840),
                  child: PhoneStage(
                    emulatorService: widget.emulatorService,
                    themeController: ctrl,
                  ),
                ),
              ),
              VerticalDivider(
                width: 1,
                thickness: 1,
                color: scheme.outlineVariant.withValues(alpha: 0.35),
              ),
              // Right Workspace Pane with animated M3 fade + subtle slide transition
              Expanded(
                flex: 6,
                child: AnimatedSwitcher(
                  duration: ctrl.scaleDuration(
                    const Duration(milliseconds: 240),
                  ),
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeInCubic,
                  transitionBuilder: (child, animation) {
                    final slide = Tween<Offset>(
                      begin: const Offset(0.025, 0),
                      end: Offset.zero,
                    ).animate(animation);
                    return FadeTransition(
                      opacity: animation,
                      child: SlideTransition(position: slide, child: child),
                    );
                  },
                  child: _buildActiveTab(),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
