// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/features/dataset/domain/models/substance_dataset.dart';
import 'package:zadrya/features/journal/domain/models/ingestion.dart';
import 'package:zadrya/features/journal/domain/models/ingestion_route.dart';
import 'package:zadrya/features/substances/domain/curve/effect_duration.dart';
import 'package:zadrya/features/substances/domain/curve/intensity_curve.dart';

/// The reference cases (test/fixtures/README.md).
final Map<String, Object?> fixture = jsonDecode(
  File('test/fixtures/substances/intensity_curve.json').readAsStringSync(),
) as Map<String, Object?>;

final origin = DateTime.utc(2026, 12, 1, 20);

DateTime minutesAfterOrigin(num minutes) =>
    origin.add(Duration(milliseconds: (minutes * 60000).round()));

Ingestion ingestionFrom(int index, Map<String, Object?> json) => Ingestion(
  id: '019ad2a0-0000-7000-8000-${(index + 1).toString().padLeft(12, '0')}',
  experienceId: '019ad2a0-0000-7000-8000-0000000000e1',
  substanceRef: json['substance'] as String? ?? 'Example',
  route: IngestionRoute.parse(json['route'] as String? ?? 'oral'),
  dose: (json['dose'] as num?)?.toDouble(),
  units: json['units']! as String,
  startAt: minutesAfterOrigin(json['at']! as num),
  endAt: json['end'] == null ? null : minutesAfterOrigin(json['end']! as num),
  zoneId: 'Europe/Madrid',
  isPlanned: json['planned'] as bool? ?? false,
  customUnitId: json['customUnit'] as String?,
);

Matcher near(Object? expected, double tolerance) =>
    expected == null ? isNull : closeTo(expected as num, tolerance);

Matcher instantAt(Object? minutes) =>
    minutes == null ? isNull : equals(minutesAfterOrigin(minutes as num));

void main() {
  group('SubstanceTimeline.build', () {
    for (final raw in fixture['cases']! as List<Object?>) {
      final entry = raw! as Map<String, Object?>;
      test('${entry['name']} (${entry['source']})', () {
        final roaJson = entry.containsKey('roa')
            ? entry['roa']
            : fixture['base'];
        final ingestions = [
          for (final (i, json)
              in (entry['ingestions']! as List<Object?>).indexed)
            ingestionFrom(i, json! as Map<String, Object?>),
        ];
        SubstanceTimeline build() => SubstanceTimeline.build(
          ingestions: ingestions,
          roa: roaJson == null ? null : Roa.fromJson(roaJson),
        );
        final expected = entry['expect']! as Map<String, Object?>;
        final tolerance = (entry['tolerance'] as num? ?? 1e-9).toDouble();
        if (expected['error'] case final String name) {
          expect(
            build,
            throwsA(isA<ArgumentError>().having((e) => e.name, 'name', name)),
          );
          return;
        }
        final timeline = build();
        expect(timeline.ingestions, ingestions);
        if (expected['missing'] case final String reason) {
          expect(
            timeline,
            isA<MissingDurationData>().having(
              (m) => m.reason.name,
              'reason',
              reason,
            ),
          );
          return;
        }
        final curve = timeline as IntensityCurve;
        expect(curve.origin, origin);
        expect(curve.isApproximate, expected['approximate']);
        expect(curve.isEndKnown, expected['endKnown'] ?? true);
        if (expected['hasPlanned'] case final bool hasPlanned) {
          expect(curve.hasPlanned, hasPlanned);
        }
        expect(curve.peak, near(expected['peak'], tolerance));
        expect(curve.units, expected['units']);
        expect(curve.effectsEndAt, instantAt(expected['effectsEnd']));
        expect(curve.offsetStartAt, instantAt(expected['offsetStart']));
        expect(curve.redoseAt, instantAt(expected['redoseAt']));
        expect(curve.afterglowEndAt, instantAt(expected['afterglowEnd']));
        final effects = expected['effects']! as List<Object?>;
        expect(curve.effects, hasLength(effects.length));
        for (final (i, raw) in effects.indexed) {
          final want = raw! as Map<String, Object?>;
          final effect = curve.effects[i];
          expect(effect.ingestion, ingestions[i]);
          expect(effect.height, near(want['height'], tolerance));
          expect(effect.relativeDose, near(want['relativeDose'], tolerance));
          expect(effect.offsetStartAt, instantAt(want['offsetStart']));
          expect(effect.redoseAt, instantAt(want['redoseAt']));
          expect(effect.effectsEndAt, instantAt(want['effectsEnd']));
          expect(effect.afterglowEndAt, instantAt(want['afterglowEnd']));
          expect(effect.isPlanned, want['planned']);
        }
        for (final raw in expected['readings']! as List<Object?>) {
          final want = raw! as Map<String, Object?>;
          final reading = curve.readingAt(
            minutesAfterOrigin(want['at']! as num),
          );
          final at = 'at ${want['at']}';
          expect(reading.height, near(want['height'], tolerance), reason: at);
          if (want.containsKey('lowest')) {
            expect(reading.lowest, near(want['lowest'], tolerance), reason: at);
            expect(
              reading.highest,
              near(want['highest'], tolerance),
              reason: at,
            );
          }
          expect(
            reading.percentOfPeak,
            near(want['percent'], tolerance * 100),
            reason: at,
          );
          expect(
            reading.equivalentDose,
            near(want['equivalentDose'], tolerance * 100),
            reason: at,
          );
        }
      });
    }
  });

  test('every bundled curve has a redose time only when its end is known', () {
    final dataset = SubstanceDataset.fromJson(
      jsonDecode(File('assets/dataset/substances.json').readAsStringSync())
          as Map<String, Object?>,
    );
    final open = <String>[];
    for (final substance in dataset.substances) {
      for (final roa in substance.roas) {
        final timeline = SubstanceTimeline.build(
          ingestions: [
            ingestionFrom(0, {
              'at': 0,
              'units': roa.dose?.units ?? 'mg',
              'route': roa.route.name,
            }),
          ],
          roa: roa,
        );
        if (timeline is! IntensityCurve) continue;
        final name = '${substance.name}, ${roa.route.name}';
        final isEndKnown = EffectDuration.of(roa.duration)!.isEndKnown;
        expect(timeline.isEndKnown, isEndKnown, reason: name);
        expect(timeline.redoseAt != null, isEndKnown, reason: name);
        expect(timeline.effects.single.redoseAt, timeline.redoseAt);
        if (!isEndKnown) open.add(name);
      }
    }
    // The 18 listed in effect_duration.json without Gaboxadol, which has no
    // curve.
    expect(open, hasLength(17));
    expect(open, isNot(contains('Gaboxadol, oral')));
  });

  group('IntensityCurve', () {
    final roa = Roa.fromJson(fixture['base']);
    final ingestion = ingestionFrom(0, {'at': 0, 'dose': 100, 'units': 'mg'});
    final curve = SubstanceTimeline.build(
      ingestions: [ingestion],
      roa: roa,
    ) as IntensityCurve;

    test('the shading always contains the expected curve', () {
      for (var minute = 0; minute <= 340; minute += 5) {
        final reading = curve.readingAt(minutesAfterOrigin(minute));
        expect(reading.lowest, lessThanOrEqualTo(reading.height + 1e-12));
        expect(reading.highest, greaterThanOrEqualTo(reading.height - 1e-12));
      }
    });

    test('reads zero before the first ingestion', () {
      final reading = curve.readingAt(minutesAfterOrigin(-10));
      expect(reading.height, 0);
      expect(reading.highest, 0);
    });
  });
}
