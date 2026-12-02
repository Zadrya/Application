// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/features/substances/domain/curve/piecewise_linear.dart';

void main() {
  final triangle = PiecewiseLinear(const [0, 10, 20], const [0, 1, 0]);

  group('PiecewiseLinear', () {
    test('interpolates between points and is zero outside them', () {
      expect(triangle.valueAt(-1), 0);
      expect(triangle.valueAt(5), 0.5);
      expect(triangle.valueAt(10), 1);
      expect(triangle.valueAt(15), 0.5);
      expect(triangle.valueAt(20), 0);
      expect(triangle.valueAt(21), 0);
      expect(PiecewiseLinear(const [], const []).valueAt(0), 0);
    });

    test('takes the later of two points at the same x', () {
      final step = PiecewiseLinear(const [0, 0, 10], const [0, 1, 0]);
      expect(step.valueAt(0), 1);
    });

    test('refuses unsorted or mismatched points', () {
      expect(
        () => PiecewiseLinear(const [1, 0], const [0, 0]),
        throwsArgumentError,
      );
      expect(
        () => PiecewiseLinear(const [0, 1], const [0]),
        throwsArgumentError,
      );
    });

    test('scales, shifts and integrates', () {
      expect(triangle.scaled(2).valueAt(10), 2);
      expect(triangle.shifted(5).valueAt(15), 1);
      expect(triangle.integralTo(10), 5);
      expect(triangle.integralTo(20), 10);
      expect(triangle.integralTo(100), 10);
      expect(triangle.integralTo(-5), 0);
      expect(triangle.max, 1);
    });

    test('spreads over a length as the mean over the window before x', () {
      final spread = triangle.spread(20);
      // Mean of the triangle over [0, 20] is 10 / 20.
      expect(spread.valueAt(20), closeTo(0.5, 1e-12));
      expect(spread.valueAt(40), 0);
      expect(triangle.spread(0), same(triangle));
    });

    test('sums', () {
      final sum = PiecewiseLinear.sum([triangle, triangle.shifted(10)]);
      expect(sum.valueAt(10), 1);
      expect(sum.valueAt(15), 1);
      expect(sum.valueAt(25), 0.5);
    });

    test('finds the envelope with a point where two curves cross', () {
      final rising = PiecewiseLinear(const [0, 10], const [0, 1]);
      final falling = PiecewiseLinear(const [0, 0, 10], const [0, 1, 0]);
      final upper = PiecewiseLinear.envelope([rising, falling], upper: true);
      final lower = PiecewiseLinear.envelope([rising, falling], upper: false);
      expect(upper.xs, contains(5));
      expect(upper.valueAt(5), closeTo(0.5, 1e-12));
      expect(upper.valueAt(2), closeTo(0.8, 1e-12));
      expect(lower.valueAt(2), closeTo(0.2, 1e-12));
      expect(lower.valueAt(8), closeTo(0.2, 1e-12));
    });
  });
}
