import 'package:flutter_test/flutter_test.dart';
import 'package:tassve_workbench/services/telemetry_service.dart';

void main() {
  group('TelemetryParser /proc/stat', () {
    test('parses aggregate cpu line and ignores per-core cpu0', () {
      expect(
        TelemetryParser.parseProcStatLine('cpu0 100 20 30 400 0 0 0 0 0'),
        isNull,
      );
      final t1 = TelemetryParser.parseProcStatLine(
        'cpu  3314 110 1509 44 0 3 7 0 0',
      );
      final t2 = TelemetryParser.parseProcStatLine(
        'cpu  3345 131 1530 79 0 3 7 0 0',
      );
      expect(t1, isNotNull);
      expect(t2, isNotNull);

      final delta = TelemetryParser.computeCpuDelta(t1!, t2!);
      expect(delta.totalBusyPct, closeTo(67.59, 0.05));
      expect(delta.idlePct, closeTo(32.41, 0.05));
      expect(delta.userPct, closeTo(48.15, 0.05));
      expect(delta.systemPct, closeTo(19.44, 0.05));
    });

    test('handles zero delta and counter wrap safely', () {
      const a = CpuTickSample(user: 100, nice: 0, system: 50, idle: 200);
      final zero = TelemetryParser.computeCpuDelta(a, a);
      expect(zero.totalBusyPct, 0.0);
      expect(zero.idlePct, 100.0);

      const wrapped = CpuTickSample(user: 10, nice: 0, system: 5, idle: 20);
      final wrapRes = TelemetryParser.computeCpuDelta(a, wrapped);
      expect(wrapRes.totalBusyPct, 0.0);
      expect(wrapRes.idlePct, 100.0);
    });
  });

  group('TelemetryParser /proc/meminfo (ICS)', () {
    test('computes activeUsedMb, cachedMb, freeMb without MemAvailable', () {
      const sample = '''
MemTotal:         341560 kB
MemFree:          146240 kB
Buffers:              16 kB
Cached:            87308 kB
SwapCached:            0 kB
''';
      final mem = TelemetryParser.parseProcMeminfo(sample);
      expect(mem, isNotNull);
      expect(mem!.totalMb, closeTo(333.55, 0.05));
      expect(mem.freeMb, closeTo(142.81, 0.05));
      expect(mem.cachedMb, closeTo(85.28, 0.05));
      expect(mem.activeUsedMb, closeTo(105.46, 0.05));
      expect(mem.reservedGapMb, closeTo(63.55, 0.05));
    });

    test('returns null when MemTotal missing', () {
      expect(TelemetryParser.parseProcMeminfo('MemFree: 1000 kB\n'), isNull);
    });
  });

  group('TelemetryParser Android 4.0.3 Toolbox df', () {
    test('parses K/M/G units and filters to target mounts', () {
      const dfSample = '''
Filesystem             Size   Used   Free   Blksize
/dev                   166M    32K   166M   4096
/mnt/asec              166M     0K   166M   4096
/system                775M   161M   614M   4096
/data                  174M     6M   168M   4096
/cache                  64M     1M    62M   4096
/mnt/sdcard            509M    24K   509M   4096
''';
      final parts = TelemetryParser.parseAndroidDf(dfSample);
      expect(parts.map((p) => p.mount).toList(), <String>[
        '/system',
        '/data',
        '/cache',
        '/mnt/sdcard',
      ]);
      expect(parts[0].usedMb, 161.0);
      expect(parts[0].totalMb, 775.0);
      expect(parts[0].percent, 21);
      expect(parts[3].usedMb, closeTo(24.0 / 1024.0, 0.001));
      expect(TelemetryParser.parseSizeToMb('1.5G'), 1536.0);
    });

    test('parses Android 4.4.4 KitKat df decimals and /storage/sdcard alias', () {
      const kkDf = '''
Filesystem               Size     Used     Free   Blksize
/dev                   165.6M   132.0K   165.4M   4096
/system                541.9M   261.9M   280.0M   4096
/data                  177.0M    14.2M   162.8M   4096
/cache                  65.0M     4.1M    60.9M   4096
/mnt/media_rw/sdcard   510.0M    22.0K   510.0M   2048
/storage/sdcard        510.0M    22.0K   510.0M   2048
''';
      final parts = TelemetryParser.parseAndroidDf(kkDf);
      expect(parts.map((p) => p.mount).toList(), <String>[
        '/system',
        '/data',
        '/cache',
        '/storage/sdcard',
      ]);
      expect(parts[0].totalMb, closeTo(541.9, 0.01));
      expect(parts[0].usedMb, closeTo(261.9, 0.01));
      expect(parts[1].totalMb, closeTo(177.0, 0.01));
      expect(parts[3].totalMb, closeTo(510.0, 0.01));
    });
  });
}
