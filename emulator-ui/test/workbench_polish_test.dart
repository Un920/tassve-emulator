import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tassve_workbench/services/emulator_process_service.dart';
import 'package:tassve_workbench/services/slot_service.dart';
import 'package:tassve_workbench/services/workspace_path_resolver.dart';
import 'package:tassve_workbench/theme/theme_controller.dart';
import 'package:tassve_workbench/ui/widgets/phone_stage.dart';
import 'package:tassve_workbench/ui/workbench_shell.dart';

WorkspacePaths _buildTempPaths(Directory root) {
  final sep = Platform.pathSeparator;
  final artifacts = '${root.path}${sep}artifacts';
  return WorkspacePaths(
    repoRoot: root.path,
    artifactsDir: artifacts,
    launchScriptPath: '${root.path}${sep}scripts${sep}launch_emu.ps1',
    stopScriptPath: '${root.path}${sep}scripts${sep}stop_emu.ps1',
    checkpointScriptPath: '${root.path}${sep}scripts${sep}checkpoint_avd.ps1',
    adbExecutablePath: 'adb',
    emuBootLogPath: '$artifacts${sep}emu_boot.log',
    screenshotsDir: '$artifacts${sep}screenshots',
    checkpointsDir: '$artifacts${sep}checkpoints',
    logsDir: '$artifacts${sep}logs',
    avdDir: '$artifacts${sep}avd',
    slotsRegistryPath: '$artifacts${sep}avd${sep}slots.json',
    settingsPath: '$artifacts${sep}workbench_settings.json',
  );
}

void main() {
  testWidgets(
    'WorkbenchShell has no Checkpoints tab, zero placeholders, and zero overflow across sizes',
    (tester) async {
      final tempDir = Directory.systemTemp.createTempSync('tassve_shell_test_');
      try {
        final paths = _buildTempPaths(tempDir);
        final slots = SlotService(
          avdDir: paths.avdDir,
          slotsRegistryPath: paths.slotsRegistryPath,
          isEmulatorStopped: () => true,
        );
        // Seed long slot description matching live tassve_kk_mod overflow case.
        File(paths.slotsRegistryPath).parent.createSync(recursive: true);
        File(paths.slotsRegistryPath).writeAsStringSync('''
{
  "activeSlotId": "tassve_kk_mod",
  "slots": [
    {
      "id": "tassve_ics_base",
      "name": "ICS 4.0.3 (Baseline)",
      "avdName": "tassve_ics_base",
      "apiLevel": 15,
      "androidVersion": "4.0.3",
      "targetRom": "CM9 Beta 5.1 MTD",
      "description": "ICS baseline",
      "isBaseline": true
    },
    {
      "id": "tassve_kk_mod",
      "name": "KitKat 4.4.4 (M3 Mod)",
      "avdName": "tassve_kk_mod",
      "apiLevel": 19,
      "androidVersion": "4.4.4",
      "targetRom": "CM11 Final MTD (M3 Mod)",
      "description": "Isolated Milestone 3 modded KitKat slot",
      "isBaseline": false
    }
  ]
}
''');
        final emuService = EmulatorProcessService(
          paths: paths,
          slotService: slots,
        );
        final themeCtrl = ThemeController();

        addTearDown(() {
          emuService.dispose();
          themeCtrl.dispose();
          if (tempDir.existsSync()) {
            tempDir.deleteSync(recursive: true);
          }
        });

        for (final size in const <Size>[
          Size(1120, 630),
          Size(1280, 720),
          Size(1920, 1080),
        ]) {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;

          await tester.pumpWidget(
            MaterialApp(
              theme: themeCtrl.buildTheme(Brightness.dark),
              home: WorkbenchShell(
                themeController: themeCtrl,
                emulatorService: emuService,
              ),
            ),
          );
          await tester.pump(const Duration(milliseconds: 100));

          expect(tester.takeException(), isNull, reason: 'overflow at $size');

          // NavigationRail must not contain Checkpoints tab.
          expect(find.text('Dashboard'), findsWidgets);
          expect(find.text('Logcat'), findsOneWidget);
          expect(find.text('Tools'), findsOneWidget);
          expect(find.text('Checkpoints'), findsNothing);

          // Pre-boot Dashboard must not show stale M1.3 ICS placeholder numbers.
          expect(find.text('9%'), findsNothing);
          expect(find.text('126 MB'), findsNothing);
          expect(find.textContaining('161M / 775M'), findsNothing);
          expect(find.textContaining('39.2 s'), findsNothing);
          expect(find.text('--'), findsWidgets);

          // Open ROM Slot popup menu and assert zero RenderFlex overflow.
          final slotBadge = find.byIcon(Icons.layers_outlined).first;
          await tester.tap(slotBadge);
          await tester.pump(const Duration(milliseconds: 300));
          expect(
            tester.takeException(),
            isNull,
            reason: 'ROM popup overflow at $size',
          );
          expect(
            find.textContaining('CM11 Final MTD (M3 Mod)'),
            findsOneWidget,
          );

          // Dismiss popup menu.
          await tester.tapAt(const Offset(5, 5));
          await tester.pump(const Duration(milliseconds: 300));
        }

        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
      } catch (_) {
        if (tempDir.existsSync()) {
          tempDir.deleteSync(recursive: true);
        }
        rethrow;
      }
    },
  );

  testWidgets('screenshot SnackBar auto-dismisses even with Open Folder action',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () {
                ScaffoldMessenger.of(context).showSnackBar(
                  buildScreenshotSavedSnackBar(
                    context: context,
                    filename: 'tassve_test.png',
                    onOpenFolder: () {},
                  ),
                );
              },
              child: const Text('Save'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Save'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Saved tassve_test.png'), findsOneWidget);
    expect(find.text('Open Folder'), findsOneWidget);

    await tester.pump(kScreenshotSnackBarDuration + const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('Saved tassve_test.png'), findsNothing);
  });
}
