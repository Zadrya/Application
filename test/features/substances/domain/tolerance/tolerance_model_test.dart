// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/features/dataset/domain/models/substance_dataset.dart';
import 'package:zadrya/features/journal/domain/models/ingestion.dart';
import 'package:zadrya/features/journal/domain/models/ingestion_route.dart';
import 'package:zadrya/features/substances/domain/tolerance/tolerance_model.dart';

/// The reference cases (test/fixtures/README.md).
final Map<String, Object?> fixture = jsonDecode(
  File('test/fixtures/substances/tolerance/tolerance_cases.json')
      .readAsStringSync(),
) as Map<String, Object?>;

ToleranceCatalog catalogFrom(Map<String, Object?> json) {
  final tolerances = json['tolerances']! as Map<String, Object?>;
  return ToleranceCatalog(
    tolerances: {
      for (final MapEntry(:key, :value) in tolerances.entries)
        key: value == null
            ? null
            : Tolerance.fromJson(value as Map<String, Object?>),
    },
    groups: [
      for (final group in json['groups']! as List<Object?>)
        SubstanceGroup.fromJson(group),
    ],
  );
}

DateTime instant(Object? value) => DateTime.parse(value! as String);

Ingestion ingestionFrom(int index, Map<String, Object?> json) => Ingestion(
  id:
      '019ad2a0-0000-7000-8000-'
      '${(json['id'] as int? ?? index).toString().padLeft(12, '0')}',
  experienceId: '019ad2a0-0000-7000-8000-0000000000e1',
  substanceRef: json['substance']! as String,
  route: IngestionRoute.parse('oral'),
  dose: json.containsKey('dose') ? (json['dose'] as num?)?.toDouble() : 100,
  units: 'mg',
  startAt: instant(json['startAt']),
  endAt: json['endAt'] == null ? null : instant(json['endAt']),
  zoneId: 'Europe/Madrid',
  isPlanned: json['isPlanned'] as bool? ?? false,
  consumerName: json['consumerName'] as String?,
);

List<ToleranceWindow> windowsFrom(Object? json) => [
  for (final raw in json! as List<Object?>)
    switch (raw! as List<Object?>) {
      [final kind, final start, final end] => ToleranceWindow(
        ToleranceWindowKind.values.byName(kind! as String),
        instant(start),
        instant(end),
      ),
      _ => throw FormatException('a window is [kind, start, end]: $raw'),
    },
];

void expectUnrecovered(
  ToleranceTimeline timeline,
  Object? json, {
  required bool includeCross,
}) {
  for (final raw in json as List<Object?>? ?? const []) {
    final [at, share] = raw! as List<Object?>;
    expect(
      timeline.unrecoveredAt(instant(at), includeCross: includeCross),
      closeTo((share! as num).toDouble(), 1e-9),
      reason: 'unrecovered share at $at',
    );
  }
}

void main() {
  final catalog = catalogFrom(fixture['catalog']! as Map<String, Object?>);

  group('reference cases', () {
    for (final raw in fixture['cases']! as List<Object?>) {
      final entry = raw! as Map<String, Object?>;
      test('${entry['name']} (${entry['source']})', () {
        final ingestions = [
          for (final (i, json)
              in (entry['ingestions']! as List<Object?>).indexed)
            ingestionFrom(i, json! as Map<String, Object?>),
        ];
        final consumer = entry['consumer'] as String?;
        final estimate = entry.containsKey('group')
            ? estimateGroupTolerance(
                catalog,
                entry['group']! as String,
                ingestions,
                consumer: consumer,
              )
            : estimateSubstanceTolerance(
                catalog,
                entry['substance']! as String,
                ingestions,
                consumer: consumer,
              );
        final expected = entry['expect']! as Map<String, Object?>;
        if (expected['noData'] case final String reason) {
          expect(
            estimate,
            NoToleranceData(NoToleranceDataReason.values.byName(reason)),
          );
          return;
        }
        final timeline = estimate as ToleranceTimeline;
        expect(timeline.contributions, hasLength(expected['contributions']));
        if (expected['contributionIngestions'] case final List<Object?> order) {
          expect(
            [for (final c in timeline.contributions) c.ingestion],
            [for (final i in order) ingestions[i! as int]],
          );
        }
        if (expected['uncounted'] case final List<Object?> indexes) {
          expect(timeline.uncounted, [
            for (final i in indexes) ingestions[i! as int],
          ]);
        }
        if (expected.containsKey('windows')) {
          expect(timeline.windows(), windowsFrom(expected['windows']));
        }
        if (expected.containsKey('directWindows')) {
          expect(
            timeline.windows(includeCross: false),
            windowsFrom(expected['directWindows']),
          );
        }
        if (expected.containsKey('buildUp')) {
          expect(timeline.buildUp, expected['buildUp']);
        }
        if (expected.containsKey('contributionBuildUps')) {
          expect([
            for (final c in timeline.contributions) c.buildUp,
          ], expected['contributionBuildUps']);
        }
        expectUnrecovered(
          timeline,
          expected['unrecovered'],
          includeCross: true,
        );
        expectUnrecovered(
          timeline,
          expected['directUnrecovered'],
          includeCross: false,
        );
      });
    }
  });

  group('the bundled dataset', () {
    final dataset = SubstanceDataset.fromJson(
      jsonDecode(File('assets/dataset/substances.json').readAsStringSync()),
    );
    final bundled = ToleranceCatalog.of(dataset);
    final start = DateTime.utc(2026, 11, 1, 20);
    final catalogJson = fixture['catalog']! as Map<String, Object?>;

    test('has the tolerance of every real substance of the fixture', () {
      final byName = {for (final s in dataset.substances) s.name: s};
      final tolerances = catalogJson['tolerances']! as Map<String, Object?>;
      for (final MapEntry(:key, :value) in tolerances.entries) {
        if (key.startsWith('Synthetic ')) continue;
        expect(byName, contains(key));
        expect(byName[key]!.tolerance?.toJson(), value, reason: key);
      }
    });

    test('has every member of the fixture groups', () {
      final byId = {for (final g in dataset.crossToleranceGroups) g.id: g};
      for (final raw in catalogJson['groups']! as List<Object?>) {
        final group = SubstanceGroup.fromJson(raw);
        expect(byId, contains(group.id));
        expect(byId[group.id]!.members, containsAll(group.members));
      }
    });

    test('gives the times of the reference cases', () {
      final psilocybin = ingestionFrom(0, {
        'substance': 'Psilocybin mushrooms',
        'startAt': '2026-11-01T20:00:00.000Z',
      });
      final estimate = estimateSubstanceTolerance(
        bundled,
        'Psilocybin mushrooms',
        [psilocybin],
      ) as ToleranceTimeline;
      expect(estimate.windows(), [
        ToleranceWindow(
          ToleranceWindowKind.recovering,
          start,
          start.add(const Duration(days: 3)),
        ),
        ToleranceWindow(
          ToleranceWindowKind.partlyRecovered,
          start.add(const Duration(days: 3)),
          start.add(const Duration(days: 7)),
        ),
      ]);
    });

    test('knows the cross-tolerance groups', () {
      final lsd = ingestionFrom(0, {
        'substance': 'LSD',
        'startAt': '2026-11-01T20:00:00.000Z',
      });
      final estimate = estimateGroupTolerance(bundled, 'psychedelics', [
        lsd,
      ]) as ToleranceTimeline;
      expect(estimate.contributions.single.isCross, isFalse);
      expect(
        estimateSubstanceTolerance(bundled, 'Psilocybin mushrooms', [lsd]),
        isA<ToleranceTimeline>().having(
          (t) => t.contributions.single.isCross,
          'isCross',
          isTrue,
        ),
      );
    });
  });

  group('value types', () {
    final at = DateTime.utc(2026, 11, 2);
    test('compare by value', () {
      const noData = NoToleranceData(NoToleranceDataReason.noTimes);
      expect(noData.hashCode, NoToleranceDataReason.noTimes.hashCode);
      final window = ToleranceWindow(
        ToleranceWindowKind.partlyRecovered,
        at,
        at,
      );
      expect(
        window,
        ToleranceWindow(ToleranceWindowKind.partlyRecovered, at, at),
      );
      expect(
        window.hashCode,
        ToleranceWindow(ToleranceWindowKind.partlyRecovered, at, at).hashCode,
      );
      expect(window.toString(), contains('partlyRecovered'));
    });

    test('a timeline cannot be changed', () {
      final timeline = ToleranceTimeline(
        contributions: const [],
        uncounted: const [],
      );
      expect(timeline.windows(), isEmpty);
      expect(
        () => timeline.uncounted.add(
          ingestionFrom(0, {
            'substance': 'LSD',
            'startAt': '2026-11-01T20:00:00.000Z',
          }),
        ),
        throwsUnsupportedError,
      );
    });
  });
}
