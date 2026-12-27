import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tassve_workbench/services/checkpoint_service.dart';
import 'package:tassve_workbench/services/slot_service.dart';
import 'package:tassve_workbench/services/workspace_path_resolver.dart';

void main() {
  late Directory tempRoot;
  late Directory avdDir;
  late Directory checkpointsRoot;
  late String slotsPath;

  setUp(() async {
    tempRoot = await Directory.systemTemp.createTemp('tassve_slot_test_');
    avdDir = Directory('${tempRoot.path}${Platform.pathSeparator}avd');
    checkpointsRoot =
        Directory('${tempRoot.path}${Platform.pathSeparator}checkpoints');
    await avdDir.create(recursive: true);
    await checkpointsRoot.create(recursive: true);
    slotsPath = '${avdDir.path}${Platform.pathSeparator}slots.json';
  });

  tearDown(() async {
    if (await tempRoot.exists()) {
      await tempRoot.delete(recursive: true);
    }
  });

  group('SlotIdValidator', () {
    test('validates and sanitizes safe slot IDs', () {
      expect(SlotIdValidator.validateId('tassve_ics_base'), isNull);
      expect(SlotIdValidator.validateId('cm11-mod-2'), isNull);
      expect(SlotIdValidator.validateId(''), isNotNull);
      expect(SlotIdValidator.validateId('_leading'), isNotNull);
      expect(SlotIdValidator.validateId('bad id'), isNotNull);
      expect(SlotIdValidator.validateId('../escape'), isNotNull);
      expect(SlotIdValidator.validateId('a/b'), isNotNull);

      expect(
        SlotIdValidator.sanitizeId('  CM11 Modded #1!  '),
        'cm11_modded_1',
      );
      expect(
        SlotIdValidator.sanitizeId('---test__slot---'),
        'test_slot',
      );
    });
  });

  group('SlotService', () {
    test('auto-seeds ICS and KitKat baseline slots and persists JSON', () {
      final svc = SlotService(
        avdDir: avdDir.path,
        slotsRegistryPath: slotsPath,
        isEmulatorStopped: () => true,
      );
      addTearDown(svc.dispose);

      svc.loadSync();
      expect(svc.slots.length, 2);
      expect(svc.activeSlotId, 'tassve_ics_base');
      expect(svc.slots.any((s) => s.id == 'tassve_kk_base' && s.apiLevel == 19),
          isTrue);
      expect(File(slotsPath).existsSync(), isTrue);

      final parsed = jsonDecode(File(slotsPath).readAsStringSync())
          as Map<String, dynamic>;
      expect(parsed['activeSlotId'], 'tassve_ics_base');
      expect((parsed['slots'] as List).length, 2);
    });

    test('blocks switchSlot while emulator is not Stopped', () async {
      var stopped = false;
      final svc = SlotService(
        avdDir: avdDir.path,
        slotsRegistryPath: slotsPath,
        isEmulatorStopped: () => stopped,
      );
      addTearDown(svc.dispose);
      svc.loadSync();

      final blocked = await svc.switchSlot('tassve_kk_base');
      expect(blocked.ok, isFalse);
      expect(svc.activeSlotId, 'tassve_ics_base');

      stopped = true;
      RomSlot? notifiedSlot;
      final svc2 = SlotService(
        avdDir: avdDir.path,
        slotsRegistryPath: slotsPath,
        isEmulatorStopped: () => stopped,
        onActiveSlotChanged: (slot) => notifiedSlot = slot,
      );
      addTearDown(svc2.dispose);
      svc2.loadSync();

      final allowed = await svc2.switchSlot('tassve_kk_base');
      expect(allowed.ok, isTrue);
      expect(svc2.activeSlotId, 'tassve_kk_base');
      expect(notifiedSlot?.id, 'tassve_kk_base');
    });

    test('clones AVD excluding lock files and rewrites paths/ids', () async {
      final sep = Platform.pathSeparator;
      final srcDir = Directory('${avdDir.path}${sep}tassve_ics_base.avd');
      await srcDir.create(recursive: true);
      await File('${avdDir.path}${sep}tassve_ics_base.ini').writeAsString(
        'avd.ini.encoding=UTF-8\n'
        'path=${srcDir.path}\n'
        'path.rel=avd${sep}tassve_ics_base.avd\n'
        'target=android-15\n',
      );
      await File('${srcDir.path}${sep}config.ini').writeAsString(
        'AvdId=tassve_ics_base\n'
        'avd.ini.displayname=tassve_ics_base\n'
        'sdcard.path=${srcDir.path}${sep}sdcard.img\n',
      );
      await File('${srcDir.path}${sep}sdcard.img').writeAsString('sddata');
      await File('${srcDir.path}${sep}userdata-qemu.img').writeAsString('ud');
      await File('${srcDir.path}${sep}hardware-qemu.ini').writeAsString('tmp');
      await File('${srcDir.path}${sep}multiinstance.lock').writeAsString('lk');

      final svc = SlotService(
        avdDir: avdDir.path,
        slotsRegistryPath: slotsPath,
        isEmulatorStopped: () => true,
      );
      addTearDown(svc.dispose);
      svc.loadSync();

      final res = await svc.cloneSlot(
        sourceId: 'tassve_ics_base',
        newId: 'tassve_ics_mod1',
        newName: 'ICS Mod 1',
      );
      expect(res.ok, isTrue);
      expect(res.slot?.isBaseline, isFalse);

      final dstDir = Directory('${avdDir.path}${sep}tassve_ics_mod1.avd');
      expect(await dstDir.exists(), isTrue);
      expect(await File('${dstDir.path}${sep}sdcard.img').exists(), isTrue);
      expect(
        await File('${dstDir.path}${sep}hardware-qemu.ini').exists(),
        isFalse,
      );
      expect(
        await File('${dstDir.path}${sep}multiinstance.lock').exists(),
        isFalse,
      );

      final dstIni =
          await File('${avdDir.path}${sep}tassve_ics_mod1.ini').readAsString();
      expect(dstIni, contains('path=${dstDir.absolute.path}'));
      expect(dstIni, contains('path.rel=avd${sep}tassve_ics_mod1.avd'));

      final dstCfg =
          await File('${dstDir.path}${sep}config.ini').readAsString();
      expect(dstCfg, contains('AvdId=tassve_ics_mod1'));
      expect(dstCfg, contains('avd.ini.displayname=tassve_ics_mod1'));
      expect(
        dstCfg,
        contains('sdcard.path=${dstDir.absolute.path}${sep}sdcard.img'),
      );

      // Baseline delete is blocked.
      final delBase = await svc.deleteSlot('tassve_kk_base');
      expect(delBase.ok, isFalse);

      // Active cloned slot delete is blocked.
      expect((await svc.switchSlot('tassve_ics_mod1')).ok, isTrue);
      final delActive = await svc.deleteSlot('tassve_ics_mod1');
      expect(delActive.ok, isFalse);

      // Switching away lets us delete the non-baseline clone.
      expect((await svc.switchSlot('tassve_ics_base')).ok, isTrue);
      final delClone = await svc.deleteSlot('tassve_ics_mod1');
      expect(delClone.ok, isTrue);
      expect(await dstDir.exists(), isFalse);
      expect(await File('${avdDir.path}${sep}tassve_ics_mod1.ini').exists(),
          isFalse);
    });
  });

  group('Per-slot checkpoint isolation', () {
    test('lists only checkpoints belonging to active AVD and protects baselines',
        () async {
      final sep = Platform.pathSeparator;
      final icsCp = Directory(
        '${CheckpointService.checkpointsDirForAvd(checkpointsRoot.path, 'tassve_ics_base')}${sep}m1_clean',
      );
      final kkCp = Directory(
        '${CheckpointService.checkpointsDirForAvd(checkpointsRoot.path, 'tassve_kk_base')}${sep}kk_clean',
      );
      await icsCp.create(recursive: true);
      await kkCp.create(recursive: true);
      await File('${icsCp.path}${sep}userdata-qemu.img').writeAsString('a');
      await File('${icsCp.path}${sep}cache.img').writeAsString('b');
      await File('${kkCp.path}${sep}userdata-qemu.img').writeAsString('c');
      await File('${kkCp.path}${sep}cache.img').writeAsString('d');

      final paths = WorkspacePaths(
        repoRoot: tempRoot.path,
        artifactsDir: tempRoot.path,
        launchScriptPath: '${tempRoot.path}${sep}launch.ps1',
        stopScriptPath: '${tempRoot.path}${sep}stop.ps1',
        checkpointScriptPath: '${tempRoot.path}${sep}checkpoint.ps1',
        adbExecutablePath: 'adb',
        emuBootLogPath: '${tempRoot.path}${sep}emu.log',
        screenshotsDir: '${tempRoot.path}${sep}screenshots',
        checkpointsDir: checkpointsRoot.path,
        logsDir: '${tempRoot.path}${sep}logs',
        avdDir: avdDir.path,
        slotsRegistryPath: slotsPath,
        settingsPath: '${tempRoot.path}${sep}workbench_settings.json',
      );

      final cpService = CheckpointService(paths: paths);
      addTearDown(cpService.dispose);

      await cpService.setActiveAvd('tassve_ics_base');
      expect(cpService.checkpoints.map((c) => c.name).toList(), ['m1_clean']);
      expect(cpService.checkpoints.first.isProtected, isTrue);

      await cpService.setActiveAvd('tassve_kk_base');
      expect(cpService.checkpoints.map((c) => c.name).toList(), ['kk_clean']);
      expect(cpService.checkpoints.first.isProtected, isTrue);

      final delKk = await cpService.deleteCheckpoint('kk_clean');
      expect(delKk.ok, isFalse);
    });
  });
}
