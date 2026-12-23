// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/features/surfaces/domain/surface_content.dart';

final taken = DateTime.utc(2026, 12, 5, 20);
final until = DateTime.utc(2026, 12, 6, 2);
final List<int> points = [100, ...List.filled(surfaceCurvePoints - 1, 0)];

SurfaceCurve curve({
  DateTime? startAt,
  List<int>? of,
  bool isApproximate = false,
}) => SurfaceCurve(
  startAt: startAt ?? taken,
  points: of ?? points,
  isApproximate: isApproximate,
);

ActiveWithNames named({
  DateTime? lastTakenAt,
  DateTime? showUntil,
  String substance = 'MDMA',
  bool isEndKnown = true,
  SurfaceCurve? curve,
}) => ActiveWithNames(
  lastTakenAt: lastTakenAt ?? taken,
  showUntil: showUntil ?? until,
  substance: substance,
  isEndKnown: isEndKnown,
  curve: curve,
);

void main() {
  test('refuses what no surface could show truthfully', () {
    final late = taken.add(const Duration(milliseconds: 1));
    for (final build in <Object Function()>[
      () => ActiveWithoutNames(lastTakenAt: taken, showUntil: taken),
      () => ActiveWithoutNames(lastTakenAt: taken.toLocal(), showUntil: until),
      () => named(substance: ' '),
      () => named(substance: 'n' * (maxSurfaceNameLength + 1)),
      () => named(isEndKnown: false, curve: curve()),
      () => named(curve: curve(startAt: late)),
      () => curve(of: points.sublist(1)),
      () => curve(of: [-1, ...points.sublist(1)]),
      () => curve(of: List.filled(surfaceCurvePoints, 0)),
    ]) {
      expect(build, throwsArgumentError);
    }
  });

  test('equal by value, so an unchanged content is not written again', () {
    expect(const NothingActive(), const NothingActive());
    final hidden = ActiveWithoutNames(lastTakenAt: taken, showUntil: until);
    expect(hidden, ActiveWithoutNames(lastTakenAt: taken, showUntil: until));
    final one = named(curve: curve());
    expect(one, named(curve: curve()));
    expect(one.hashCode, named(curve: curve()).hashCode);
    for (final other in <SurfaceContent>[
      const NothingActive(),
      hidden,
      named(),
      named(curve: curve(isApproximate: true)),
      named(curve: curve(of: [100, 1, ...points.sublist(2)])),
      named(substance: 'LSD', curve: curve()),
      named(showUntil: DateTime.utc(2026, 12, 6, 3), curve: curve()),
    ]) {
      expect(one, isNot(other));
    }
  });
}
