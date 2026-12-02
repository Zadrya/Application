// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'package:meta/meta.dart';

/// A continuous function that is linear between its points and zero outside
/// them: the shape of an intensity curve (docs/adr/0017-curve-model.md).
@immutable
final class PiecewiseLinear {
  /// Creates the function through ([xs], [ys]). [xs] must be non-decreasing
  /// and both lists of the same length; the first and last [ys] should be
  /// zero, so that the function is continuous.
  new(List<double> xs, List<double> ys)
    : xs = List.unmodifiable(xs),
      ys = List.unmodifiable(ys) {
    if (xs.length != ys.length) {
      throw ArgumentError.value(ys, 'ys', 'not as many as xs');
    }
    for (var i = 1; i < xs.length; i++) {
      if (xs[i] < xs[i - 1]) {
        throw ArgumentError.value(xs, 'xs', 'not sorted');
      }
    }
  }

  /// The sum of [functions].
  factory sum(Iterable<PiecewiseLinear> functions) {
    final all = functions.toList();
    final xs = _sortedUnique([for (final f in all) ...f.xs]);
    return PiecewiseLinear(xs, [
      for (final x in xs) all.fold(0, (total, f) => total + f.valueAt(x)),
    ]);
  }

  /// The pointwise lowest ([upper] false) or highest ([upper] true) of
  /// [functions], with a point wherever two of them cross.
  factory envelope(List<PiecewiseLinear> functions, {required bool upper}) {
    final breaks = _sortedUnique([for (final f in functions) ...f.xs]);
    final xs = <double>[...breaks];
    for (var i = 0; i + 1 < breaks.length; i++) {
      final a = breaks[i];
      final b = breaks[i + 1];
      for (var j = 0; j < functions.length; j++) {
        for (var k = j + 1; k < functions.length; k++) {
          final da = functions[j].valueAt(a) - functions[k].valueAt(a);
          final db = functions[j].valueAt(b) - functions[k].valueAt(b);
          if (da * db < 0) xs.add(a + (b - a) * da / (da - db));
        }
      }
    }
    final sorted = _sortedUnique(xs);
    return PiecewiseLinear(sorted, [
      for (final x in sorted)
        functions
            .map((f) => f.valueAt(x))
            .reduce(upper ? math.max<double> : math.min<double>),
    ]);
  }

  /// The x of each point, non-decreasing.
  final List<double> xs;

  /// The value at each point.
  final List<double> ys;

  /// The largest value, zero when there is no point.
  double get max => ys.fold(0, math.max);

  /// The value at [x].
  double valueAt(double x) {
    if (xs.isEmpty || x < xs.first || x > xs.last) return 0;
    var low = 0;
    var high = xs.length - 1;
    while (high - low > 1) {
      final middle = (low + high) ~/ 2;
      if (xs[middle] <= x) {
        low = middle;
      } else {
        high = middle;
      }
    }
    final width = xs[high] - xs[low];
    if (width == 0) return ys[high];
    return ys[low] + (ys[high] - ys[low]) * (x - xs[low]) / width;
  }

  /// This function times [factor].
  PiecewiseLinear scaled(double factor) =>
      PiecewiseLinear(xs, [for (final y in ys) y * factor]);

  /// This function moved [dx] to the right.
  PiecewiseLinear shifted(double dx) =>
      PiecewiseLinear([for (final x in xs) x + dx], ys);

  /// The area under the function from its start to [x].
  double integralTo(double x) {
    var area = 0.0;
    for (var i = 1; i < xs.length && xs[i - 1] < x; i++) {
      final end = math.min(x, xs[i]);
      final width = xs[i] - xs[i - 1];
      if (width == 0) continue;
      final yEnd = ys[i - 1] + (ys[i] - ys[i - 1]) * (end - xs[i - 1]) / width;
      area += (ys[i - 1] + yEnd) / 2 * (end - xs[i - 1]);
    }
    return area;
  }

  /// This function spread evenly over [length]: the convolution with a
  /// constant rate from 0 to [length] whose total is one, the shape of an
  /// infusion. Its value at x is the mean of this function over
  /// [x - length, x]. The result is exact at every point where the
  /// convolution changes formula and sampled [samples] times in between,
  /// where it is quadratic.
  PiecewiseLinear spread(double length, {int samples = 8}) {
    if (length <= 0 || xs.isEmpty) return this;
    final breaks = _sortedUnique([...xs, for (final x in xs) x + length]);
    final points = <double>[];
    for (var i = 0; i < breaks.length; i++) {
      points.add(breaks[i]);
      if (i + 1 == breaks.length) break;
      final step = (breaks[i + 1] - breaks[i]) / (samples + 1);
      for (var k = 1; k <= samples; k++) {
        points.add(breaks[i] + step * k);
      }
    }
    return PiecewiseLinear(points, [
      for (final x in points) (integralTo(x) - integralTo(x - length)) / length,
    ]);
  }

  static List<double> _sortedUnique(List<double> values) =>
      (values.toSet().toList()..sort());
}
