// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/features/dataset/domain/models/substance_dataset.dart';
import 'package:zadrya/features/surfaces/domain/surface_content.dart';
import 'package:zadrya/features/surfaces/domain/surface_content_rule.dart';

import '../../journal/domain/fixture_ingestions.dart';
import '../surface_fixtures.dart';

final Map<String, Object?> fixture = surfaceFixture('surface_content.json');

/// The dataset's routes of [substance]: one, oral, with the durations of the
/// fixture; null for a substance the fixture does not list.
List<Roa>? roasOf(String substance) {
  final all = fixture['durations']! as Map<String, Object?>;
  if (!all.containsKey(substance)) return null;
  final phases = all[substance] as Map<String, Object?>?;
  DurationRange? range(String phase) {
    final bounds = (phases?[phase] as List<Object?>?)?.cast<int>();
    return bounds == null
        ? null
        : DurationRange(min: bounds.first, max: bounds.last);
  }

  return [
    Roa(
      route: AdministrationRoute.oral,
      dose: const Dose(units: 'mg', commonMin: 75, strongMin: 140),
      duration: phases == null
          ? null
          : PhaseDurations(
              onset: range('onset'),
              comeup: range('comeup'),
              peak: range('peak'),
              offset: range('offset'),
              total: range('total'),
            ),
    ),
  ];
}

SurfaceContent contentOf(Map<String, Object?> entry, {bool? namesVisible}) =>
    surfaceContentAt(
      DateTime.parse(entry['now']! as String),
      ingestions: [
        for (final ingestion in entriesOf(entry, 'ingestions'))
          ingestionFrom(
            fixture['defaults']! as Map<String, Object?>,
            ingestion,
          ),
      ],
      roasOf: roasOf,
      customNames: (entry['customNames'] as Map<String, Object?>? ?? const {})
          .cast<String, String>(),
      window: Duration(minutes: entry['windowMinutes'] as int? ?? 720),
      namesVisible: namesVisible ?? entry['namesVisible'] as bool? ?? true,
    );

void main() {
  group('surfaceContentAt reference cases', () {
    for (final entry in entriesOf(fixture, 'cases')) {
      test('${entry['name']} (${entry['source']})', () {
        expect(fieldsOf(contentOf(entry)), entry['expect']);
      });
    }
  });

  test('with names hidden no case gives a name, a curve or an exact end', () {
    for (final entry in entriesOf(fixture, 'cases')) {
      final content = contentOf(entry, namesVisible: false);
      expect(content, isNot(isA<ActiveWithNames>()));
      if (content is! ActiveContent) continue;
      final shown = content.showUntil.difference(content.lastTakenAt);
      expect(shown.inMilliseconds % Duration.millisecondsPerHour, 0);
    }
  });

  test('a time range has a curve that lasts to the end', () {
    final content = contentOf({
      'now': '2026-12-05T22:00:00.000Z',
      'ingestions': [
        {
          'startAt': '2026-12-05T20:00:00.000Z',
          'endAt': '2026-12-05T21:00:00.000Z',
        },
      ],
    });
    final named = content as ActiveWithNames;
    expect(named.showUntil, DateTime.utc(2026, 12, 6, 3));
    expect(named.curve!.startAt, DateTime.utc(2026, 12, 5, 20));
    expect(named.curve!.points.last, lessThan(5));
  });
}
