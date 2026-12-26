import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:tassve_workbench/ui/tabs/workspace_tabs.dart';

void main() {
  group('RadialGaugeGeometry', () {
    test('uses 270 deg sweep starting at 135 deg', () {
      expect(RadialGaugeGeometry.startAngle, closeTo(math.pi * 0.75, 1e-12));
      expect(RadialGaugeGeometry.totalSweep, closeTo(math.pi * 1.5, 1e-12));
    });

    test('computes exact capAngle and zero-offset reserved arc start', () {
      const expectedCap =
          (math.pi * 0.75) + (math.pi * 1.5) * (270.0 / 340.0);

      expect(RadialGaugeGeometry.ramCapAngle, closeTo(expectedCap, 1e-12));
      expect(
        RadialGaugeGeometry.ramReservedStartAngle,
        equals(RadialGaugeGeometry.ramCapAngle),
      );
      expect(
        RadialGaugeGeometry.ramReservedStartAngle +
            RadialGaugeGeometry.ramReservedSweep,
        closeTo(
          RadialGaugeGeometry.startAngle + RadialGaugeGeometry.totalSweep,
          1e-12,
        ),
      );
    });
  });
}
