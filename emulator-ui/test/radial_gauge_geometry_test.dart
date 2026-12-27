import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:tassve_workbench/ui/tabs/workspace_tabs.dart';

void main() {
  group('RadialGaugeGeometry', () {
    test('uses 270 deg sweep starting at 135 deg', () {
      expect(RadialGaugeGeometry.startAngle, closeTo(math.pi * 0.75, 1e-12));
      expect(RadialGaugeGeometry.totalSweep, closeTo(math.pi * 1.5, 1e-12));
    });

    test('computes exact centered capAngle for 270 MB hardware cap', () {
      const expectedCap =
          (math.pi * 0.75) + (math.pi * 1.5) * (270.0 / 340.0);

      expect(RadialGaugeGeometry.ramCapAngle, closeTo(expectedCap, 1e-12));
      expect(
        RadialGaugeGeometry.angleForFraction(0.0),
        closeTo(RadialGaugeGeometry.startAngle, 1e-12),
      );
      expect(
        RadialGaugeGeometry.angleForFraction(1.0),
        closeTo(
          RadialGaugeGeometry.startAngle + RadialGaugeGeometry.totalSweep,
          1e-12,
        ),
      );
      expect(
        RadialGaugeGeometry.ramCapAngle,
        greaterThan(RadialGaugeGeometry.startAngle),
      );
      expect(
        RadialGaugeGeometry.ramCapAngle,
        lessThan(
          RadialGaugeGeometry.startAngle + RadialGaugeGeometry.totalSweep,
        ),
      );
    });
  });
}
