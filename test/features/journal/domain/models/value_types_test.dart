// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/features/dataset/domain/models/substance_dataset.dart';
import 'package:zadrya/features/journal/domain/models/experience.dart';
import 'package:zadrya/features/journal/domain/models/ingestion.dart';
import 'package:zadrya/features/journal/domain/models/ingestion_route.dart';

/// The reference cases (test/fixtures/README.md).
final Map<String, Object?> fixture = jsonDecode(
  File('test/fixtures/journal/value_types.json').readAsStringSync(),
) as Map<String, Object?>;

DateTime? instant(Object? value) =>
    value == null ? null : DateTime.parse(value as String);

Ingestion ingestionFrom(Map<String, Object?> json) => Ingestion(
  id: json['id']! as String,
  experienceId: json['experienceId']! as String,
  substanceRef: json['substanceRef']! as String,
  route: IngestionRoute.parse(json['route']! as String),
  dose: (json['dose'] as num?)?.toDouble(),
  units: json['units']! as String,
  isEstimate: json['isEstimate']! as bool,
  estimateDeviation: (json['estimateDeviation'] as num?)?.toDouble(),
  startAt: instant(json['startAt'])!,
  endAt: instant(json['endAt']),
  zoneId: json['zoneId']! as String,
  stomach: json['stomach'] as String?,
  consumerName: json['consumerName'] as String?,
  notes: json['notes']! as String,
  isPlanned: json['isPlanned']! as bool,
  customUnitId: json['customUnitId'] as String?,
);

Experience experienceFrom(Map<String, Object?> json) => Experience(
  id: json['id']! as String,
  title: json['title']! as String,
  locationText: json['locationText']! as String,
  notes: json['notes']! as String,
  isFavorite: json['isFavorite']! as bool,
  createdAt: instant(json['createdAt'])!,
  sortAt: instant(json['sortAt'])!,
);

/// Runs the cases of one value type of the fixture.
void referenceCases(String type, Object Function(Map<String, Object?>) build) {
  final section = fixture[type]! as Map<String, Object?>;
  final base = section['base']! as Map<String, Object?>;
  for (final raw in section['cases']! as List<Object?>) {
    final entry = raw! as Map<String, Object?>;
    final change = entry['change']! as Map<String, Object?>;
    final json = {...base, ...change};
    test('${entry['name']} (${entry['source']})', () {
      if (entry['expect'] == 'valid') {
        expect(build(json), build(json));
      } else {
        expect(
          () => build(json),
          throwsA(
            isA<ArgumentError>().having((e) => e.name, 'name', entry['field']),
          ),
        );
      }
    });
  }
}

/// One value per field, each different from the base of the fixture.
const ingestionChanges = <String, Object?>{
  'id': '019ad2a0-0000-7000-8000-000000000002',
  'experienceId': '019ad2a0-0000-7000-8000-0000000000e2',
  'substanceRef': 'LSD',
  'route': 'nasal spray',
  'dose': 120,
  'units': 'µg',
  'isEstimate': true,
  'startAt': '2026-11-30T22:15:00.001Z',
  'endAt': '2026-11-30T23:00:00.000Z',
  'zoneId': 'Europe/Lisbon',
  'stomach': 'full',
  'consumerName': 'Alex',
  'notes': 'with food',
  'isPlanned': true,
  'customUnitId': '019ad2a0-0000-7000-8000-0000000000c1',
};

const experienceChanges = <String, Object?>{
  'id': '019ad2a0-0000-7000-8000-0000000000e2',
  'title': 'Festival',
  'locationText': 'Home',
  'notes': 'Calm',
  'isFavorite': true,
  'createdAt': '2026-11-30T22:15:00.001Z',
  'sortAt': '2026-11-30T22:15:00.001Z',
};

/// Equal values have equal hashes, and changing any one field makes the
/// value differ.
void valueEquality(
  String type,
  Map<String, Object?> changes,
  Object Function(Map<String, Object?>) build,
) {
  final base =
      (fixture[type]! as Map<String, Object?>)['base']! as Map<String, Object?>;
  test('equal fields make equal values with equal hashes', () {
    expect(build(base), build({...base}));
    expect(build(base).hashCode, build({...base}).hashCode);
  });
  for (final MapEntry(:key, :value) in changes.entries) {
    test('a different $key makes a different value', () {
      expect(build({...base, key: value}), isNot(build(base)));
    });
  }
}

void main() {
  group('Ingestion reference cases', () {
    referenceCases('ingestion', ingestionFrom);
  });

  group('Ingestion', () {
    valueEquality('ingestion', ingestionChanges, ingestionFrom);

    final base =
        (fixture['ingestion']! as Map<String, Object?>)['base']!
            as Map<String, Object?>;

    test('defaults to me, not planned, no estimate and no notes', () {
      final ingestion = Ingestion(
        id: base['id']! as String,
        experienceId: base['experienceId']! as String,
        substanceRef: 'MDMA',
        route: const DatasetRoute(AdministrationRoute.oral),
        units: 'mg',
        startAt: DateTime.utc(2026, 11, 30, 22, 15),
        zoneId: 'Europe/Madrid',
      );
      expect(ingestion, ingestionFrom({...base, 'dose': null}));
    });

    for (final dose in [double.nan, double.infinity]) {
      test('refuses a dose of $dose', () {
        expect(
          () => ingestionFrom({...base, 'dose': dose}),
          throwsA(isA<ArgumentError>().having((e) => e.name, 'name', 'dose')),
        );
      });
    }

    test('a different estimateDeviation makes a different value', () {
      final estimate = {...base, 'isEstimate': true, 'estimateDeviation': 10};
      expect(
        ingestionFrom({...estimate}).hashCode,
        ingestionFrom(estimate).hashCode,
      );
      expect(
        ingestionFrom({...estimate, 'estimateDeviation': 20}),
        isNot(ingestionFrom(estimate)),
      );
    });

    test('refuses a deviation of NaN', () {
      expect(
        () => ingestionFrom({
          ...base,
          'isEstimate': true,
          'estimateDeviation': double.nan,
        }),
        throwsA(
          isA<ArgumentError>().having(
            (e) => e.name,
            'name',
            'estimateDeviation',
          ),
        ),
      );
    });
  });

  group('IngestionRoute', () {
    test('parses every dataset route name as that route', () {
      for (final route in AdministrationRoute.values) {
        final parsed = IngestionRoute.parse(route.name);
        expect(parsed, DatasetRoute(route));
        expect(parsed.name, route.name);
      }
    });

    test('parses any other name as a custom route that keeps it', () {
      final parsed = IngestionRoute.parse('nasal spray');
      expect(parsed, CustomRoute('nasal spray'));
      expect(parsed.name, 'nasal spray');
      expect(parsed.hashCode, CustomRoute('nasal spray').hashCode);
      expect(parsed, isNot(CustomRoute('Nasal spray')));
    });

    test('a custom route cannot take a dataset route name', () {
      for (final name in ['oral', 'Oral', ' oral ', 'SMOKED']) {
        expect(() => CustomRoute(name), throwsArgumentError);
      }
      // The data mapper lowercases and trims a stored route first (ADR 0014).
      expect(() => IngestionRoute.parse('Oral'), throwsArgumentError);
    });

    test('dataset routes are equal by route', () {
      const oral = DatasetRoute(AdministrationRoute.oral);
      expect(oral, const DatasetRoute(AdministrationRoute.oral));
      expect(
        oral.hashCode,
        const DatasetRoute(AdministrationRoute.oral).hashCode,
      );
      expect(oral, isNot(const DatasetRoute(AdministrationRoute.smoked)));
    });
  });

  group('Experience reference cases', () {
    referenceCases('experience', experienceFrom);
  });

  group('Experience', () {
    valueEquality('experience', experienceChanges, experienceFrom);

    test('defaults to no title, location or notes, and not favorite', () {
      final at = DateTime.utc(2026, 11, 30, 22, 15);
      final experience = Experience(
        id: '019ad2a0-0000-7000-8000-0000000000e1',
        createdAt: at,
        sortAt: at,
      );
      final base =
          (fixture['experience']! as Map<String, Object?>)['base']!
              as Map<String, Object?>;
      expect(experience, experienceFrom(base));
    });
  });
}
