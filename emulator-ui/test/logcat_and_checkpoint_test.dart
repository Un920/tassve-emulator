import 'package:flutter_test/flutter_test.dart';
import 'package:tassve_workbench/services/checkpoint_service.dart';
import 'package:tassve_workbench/services/emulator_process_service.dart';
import 'package:tassve_workbench/services/logcat_service.dart';

void main() {
  group('LogcatParser & LogcatService', () {
    test('parses threadtime lines and falls back cleanly on headers', () {
      final info = LogcatParser.parseLine(
        '12-27 03:20:01.123   102   105 I SystemServer: Activity Manager started',
        1,
      );
      expect(info.timestamp, '12-27 03:20:01.123');
      expect(info.pid, '102');
      expect(info.tid, '105');
      expect(info.level, LogcatLevel.info);
      expect(info.tag, 'SystemServer');
      expect(info.message, 'Activity Manager started');

      final err = LogcatParser.parseLine(
        '12-27 03:20:02.456   208   208 E AndroidRuntime: Fatal crash',
        2,
      );
      expect(err.level, LogcatLevel.error);

      final hdr = LogcatParser.parseLine('--------- beginning of /dev/log/main', 3);
      expect(hdr.level, LogcatLevel.info);
      expect(hdr.tag, 'logcat');
      expect(hdr.message, '--------- beginning of /dev/log/main');
    });

    test('filters by minimum level and case-insensitive keyword', () {
      final entries = <LogcatEntry>[
        LogcatParser.parseLine('12-27 01:00:00.001 1 1 V Foo: verbose msg', 1),
        LogcatParser.parseLine('12-27 01:00:00.002 1 1 I Bar: hello world', 2),
        LogcatParser.parseLine('12-27 01:00:00.003 2 2 W Baz: low memory', 3),
        LogcatParser.parseLine('12-27 01:00:00.004 3 3 E Baz: crash memory', 4),
      ];

      expect(
        LogcatParser.filterEntries(entries, minLevel: LogcatLevel.warn).length,
        2,
      );
      final q = LogcatParser.filterEntries(
        entries,
        minLevel: LogcatLevel.info,
        query: 'MEMORY',
      );
      expect(q.map((e) => e.id).toList(), <int>[3, 4]);
    });

    test('bounded buffer drops oldest entries past maxEntries', () {
      final svc = LogcatService(adbExecutablePath: 'adb', maxEntries: 3);
      addTearDown(svc.dispose);

      for (var i = 1; i <= 5; i++) {
        svc.ingestRawLine('12-27 01:00:00.00$i 1 1 I Test: msg$i');
      }
      expect(svc.entryCount, 3);
      expect(svc.entries.map((e) => e.message).toList(), <String>[
        'msg3',
        'msg4',
        'msg5',
      ]);
    });
  });

  group('CheckpointValidator & ADB text escaping', () {
    test('validates and sanitizes checkpoint names safely', () {
      expect(CheckpointValidator.validateName('m1_clean'), isNull);
      expect(CheckpointValidator.validateName('m2.3-final_01'), isNull);
      expect(CheckpointValidator.validateName(''), isNotNull);
      expect(CheckpointValidator.validateName('bad name'), isNotNull);
      expect(CheckpointValidator.validateName('../escape'), isNotNull);
      expect(CheckpointValidator.validateName('a/b'), isNotNull);

      expect(
        CheckpointValidator.sanitizeName('  My Backup #1!  '),
        'My_Backup_1',
      );
    });

    test('escapes spaces and shell metacharacters for input text', () {
      expect(
        EmulatorProcessService.escapeAdbInputText('hello world & "test"'),
        r'hello%sworld%s\&%s\"test\"',
      );
    });
  });
}
