import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tassve_workbench/services/screenshot_service.dart';
import 'package:tassve_workbench/ui/widgets/phone_stage.dart';

void main() {
  group('ViewportCoordinateMapper', () {
    test('maps local viewport coordinates accurately across scales', () {
      const sizes = <Size>[
        Size(240, 320),
        Size(480, 640),
        Size(720, 960),
        Size(315, 420),
      ];

      for (final size in sizes) {
        expect(
          ViewportCoordinateMapper.mapLocalToAndroid(Offset.zero, size),
          const math.Point<int>(0, 0),
        );
        expect(
          ViewportCoordinateMapper.mapLocalToAndroid(
            Offset(size.width, size.height),
            size,
          ),
          const math.Point<int>(239, 319),
        );
        expect(
          ViewportCoordinateMapper.mapLocalToAndroid(
            Offset(size.width / 2, size.height / 2),
            size,
          ),
          const math.Point<int>(120, 160),
        );
      }
    });

    test('clamps out-of-bounds coordinates and guards zero viewport size', () {
      expect(
        ViewportCoordinateMapper.mapLocalToAndroid(
          const Offset(-50, -10),
          const Size(480, 640),
        ),
        const math.Point<int>(0, 0),
      );
      expect(
        ViewportCoordinateMapper.mapLocalToAndroid(
          const Offset(9999, 9999),
          const Size(480, 640),
        ),
        const math.Point<int>(239, 319),
      );
      expect(
        ViewportCoordinateMapper.mapLocalToAndroid(
          const Offset(10, 20),
          Size.zero,
        ),
        const math.Point<int>(0, 0),
      );
    });
  });

  group('ViewportScaleCalculator', () {
    test('snaps integer modes to exact whole physical pixels across DPRs', () {
      for (final dpr in <double>[1.0, 1.25, 1.5, 2.0]) {
        final r1 = ViewportScaleCalculator.compute(
          mode: ViewportScaleMode.x1,
          maxLogicalWidth: 800,
          maxLogicalHeight: 1000,
          devicePixelRatio: dpr,
        );
        expect(r1.physicalMultiplier, 1);
        expect(r1.isClamped, isFalse);
        expect((r1.logicalSize.width * dpr).round(), 240);
        expect((r1.logicalSize.height * dpr).round(), 320);

        final r2 = ViewportScaleCalculator.compute(
          mode: ViewportScaleMode.x2,
          maxLogicalWidth: 800,
          maxLogicalHeight: 1000,
          devicePixelRatio: dpr,
        );
        expect(r2.physicalMultiplier, 2);
        expect(r2.isClamped, isFalse);
        expect((r2.logicalSize.width * dpr).round(), 480);
        expect((r2.logicalSize.height * dpr).round(), 640);

        // Verify touch mapping stays exact on DPR-scaled logical sizes.
        expect(
          ViewportCoordinateMapper.mapLocalToAndroid(Offset.zero, r2.logicalSize),
          const math.Point<int>(0, 0),
        );
        expect(
          ViewportCoordinateMapper.mapLocalToAndroid(
            Offset(r2.logicalSize.width, r2.logicalSize.height),
            r2.logicalSize,
          ),
          const math.Point<int>(239, 319),
        );
        expect(
          ViewportCoordinateMapper.mapLocalToAndroid(
            Offset(r2.logicalSize.width / 2, r2.logicalSize.height / 2),
            r2.logicalSize,
          ),
          const math.Point<int>(120, 160),
        );
      }
    });

    test('clamps integer scale to largest fitting physical multiple and supports Fit', () {
      // At DPR 1.0, max 500x700 fits 2x (480x640) but not 3x (720x960).
      final clamped = ViewportScaleCalculator.compute(
        mode: ViewportScaleMode.x3,
        maxLogicalWidth: 500,
        maxLogicalHeight: 700,
        devicePixelRatio: 1.0,
      );
      expect(clamped.physicalMultiplier, 2);
      expect(clamped.isClamped, isTrue);
      expect(clamped.logicalSize, const Size(480, 640));

      final fit = ViewportScaleCalculator.compute(
        mode: ViewportScaleMode.fit,
        maxLogicalWidth: 400,
        maxLogicalHeight: 600,
        devicePixelRatio: 1.25,
      );
      expect(fit.physicalMultiplier, isNull);
      expect(fit.isClamped, isFalse);
      expect(fit.logicalSize.width, lessThanOrEqualTo(400));
      expect(fit.logicalSize.height, lessThanOrEqualTo(600));
      expect(fit.logicalSize.width / fit.logicalSize.height, closeTo(0.75, 0.01));
    });
  });

  group('ScreenshotService', () {
    test('formats timestamped PNG filename', () {
      final name = ScreenshotService.buildFilename(
        DateTime(2026, 12, 27, 2, 5, 9),
      );
      expect(name, 'tassve_20261227_020509.png');
    });
  });
}
