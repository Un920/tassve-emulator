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

  group('ViewportScaleCalculator.computeFit', () {
    test('fills maximum 3:4 area with zero overflow across DPRs', () {
      for (final dpr in <double>[1.0, 1.25, 1.5, 2.0]) {
        for (final bounds in const <Size>[
          Size(380, 460),
          Size(440, 560),
          Size(680, 860),
          Size(320, 300),
        ]) {
          final fit = ViewportScaleCalculator.computeFit(
            maxLogicalWidth: bounds.width,
            maxLogicalHeight: bounds.height,
            devicePixelRatio: dpr,
          );
          expect(fit.logicalSize.width, lessThanOrEqualTo(bounds.width + 0.001));
          expect(fit.logicalSize.height, lessThanOrEqualTo(bounds.height + 0.001));
          expect(
            fit.logicalSize.width / fit.logicalSize.height,
            closeTo(0.75, 0.01),
          );
          // Physical dimensions are snapped to whole pixels.
          expect(
            (fit.logicalSize.width * dpr - fit.physicalSize.width).abs(),
            lessThan(1e-6),
          );
          expect(
            (fit.logicalSize.height * dpr - fit.physicalSize.height).abs(),
            lessThan(1e-6),
          );

          // Touch mapping stays exact on every Fit viewport size.
          expect(
            ViewportCoordinateMapper.mapLocalToAndroid(
              Offset.zero,
              fit.logicalSize,
            ),
            const math.Point<int>(0, 0),
          );
          expect(
            ViewportCoordinateMapper.mapLocalToAndroid(
              Offset(fit.logicalSize.width, fit.logicalSize.height),
              fit.logicalSize,
            ),
            const math.Point<int>(239, 319),
          );
          expect(
            ViewportCoordinateMapper.mapLocalToAndroid(
              Offset(fit.logicalSize.width / 2, fit.logicalSize.height / 2),
              fit.logicalSize,
            ),
            const math.Point<int>(120, 160),
          );
        }
      }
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
