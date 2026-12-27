import 'dart:async';
import 'dart:ui';

import 'package:material_ui/material_ui.dart';

import 'services/emulator_process_service.dart';
import 'services/settings_service.dart';
import 'services/workspace_path_resolver.dart';
import 'theme/theme_controller.dart';
import 'ui/workbench_shell.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const TassveWorkbenchApp());
}

class TassveWorkbenchApp extends StatefulWidget {
  const TassveWorkbenchApp({super.key});

  @override
  State<TassveWorkbenchApp> createState() => _TassveWorkbenchAppState();
}

class _TassveWorkbenchAppState extends State<TassveWorkbenchApp>
    with WidgetsBindingObserver {
  late final ThemeController _themeController;
  EmulatorProcessService? _emulatorService;
  String? _startupError;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WorkbenchSettingsStore? settingsStore;
    try {
      final paths = WorkspacePathResolver.resolve();
      settingsStore = WorkbenchSettingsStore(paths.settingsPath);
      final service = EmulatorProcessService(paths: paths);
      _emulatorService = service;
      unawaited(service.syncInitialStatus());
    } catch (error) {
      _startupError = error.toString();
    }
    _themeController = ThemeController(settingsStore: settingsStore);
  }

  @override
  Future<AppExitResponse> didRequestAppExit() async {
    final service = _emulatorService;
    if (service != null) {
      await service.shutdownForExit();
    }
    return AppExitResponse.exit;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _emulatorService?.dispose();
    _themeController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _themeController,
      builder: (context, _) {
        return MaterialApp(
          title: 'TassVE Workbench',
          debugShowCheckedModeBanner: false,
          themeMode: _themeController.themeMode,
          theme: _themeController.buildTheme(Brightness.light),
          darkTheme: _themeController.buildTheme(Brightness.dark),
          themeAnimationDuration: _themeController.themeAnimationDuration,
          themeAnimationCurve: Curves.easeInOutCubicEmphasized,
          home: _emulatorService != null
              ? WorkbenchShell(
                  themeController: _themeController,
                  emulatorService: _emulatorService!,
                )
              : Scaffold(
                  body: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Text(
                        'Workspace path resolution failed:\n$_startupError',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
                ),
        );
      },
    );
  }
}
