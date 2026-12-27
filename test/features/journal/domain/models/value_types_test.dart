// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/features/dataset/domain/models/substance_dataset.dart';
import 'package:zadrya/features/journal/domain/models/custom_substance.dart';
import 'package:zadrya/features/journal/domain/models/custom_unit.dart';
import 'package:zadrya/features/journal/domain/models/experience.dart';
import 'package:zadrya/features/journal/domain/models/ingestion.dart';
import 'package:zadrya/features/journal/domain/models/ingestion_route.dart';
import 'package:zadrya/features/journal/domain/models/shulgin_rating.dart';
import 'package:zadrya/features/journal/domain/models/timed_note.dart';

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

ShulginRating ratingFrom(Map<String, Object?> json) => ShulginRating(
  id: json['id']! as String,
  experienceId: json['experienceId']! as String,
  at: instant(json['at'])!,
  option: ShulginOption.parse(json['option']! as String)!,
);

TimedNote noteFrom(Map<String, Object?> json) => TimedNote(
  id: json['id']! as String,
  experienceId: json['experienceId']! as String,
  at: instant(json['at'])!,
  text: json['text']! as String,
  colorArgb: json['colorArgb']! as int,
  showInTimeline: json['showInTimeline']! as bool,
);

CustomSubstance substanceFrom(Map<String, Object?> json) => CustomSubstance(
  id: json['id']! as String,
  name: json['name']! as String,
  units: json['units']! as String,
  description: json['description']! as String,
);

CustomUnit unitFrom(Map<String, Object?> json) => CustomUnit(
  id: json['id']! as String,
  substanceRef: json['substanceRef']! as String,
  name: json['name']! as String,
  unit: json['unit']! as String,
  dosePerUnit: (json['dosePerUnit'] as num?)?.toDouble(),
  isEstimate: json['isEstimate']! as bool,
  archived: json['archived']! as bool,
  createdAt: instant(json['createdAt'])!,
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

const ratingChanges = <String, Object?>{
  'id': '019ad2a0-0000-7000-8000-0000000000a2',
  'experienceId': '019ad2a0-0000-7000-8000-0000000000e2',
  'at': '2026-11-30T23:00:00.001Z',
  'option': 'three_plus',
};

const noteChanges = <String, Object?>{
  'id': '019ad2a0-0000-7000-8000-0000000000b2',
  'experienceId': '019ad2a0-0000-7000-8000-0000000000e2',
  'at': '2026-11-30T23:00:00.001Z',
  'text': 'Ate',
  'colorArgb': 0,
  'showInTimeline': false,
};

const substanceChanges = <String, Object?>{
  'id': '019ad2a0-0000-7000-8000-0000000000d2',
  'name': 'Kratom',
  'units': 'mg',
  'description': 'Green',
};

const unitChanges = <String, Object?>{
  'id': '019ad2a0-0000-7000-8000-0000000000c2',
  'substanceRef': 'LSD',
  'name': 'tab',
  'unit': 'tab',
  'dosePerUnit': 100,
  'isEstimate': false,
  'archived': true,
  'createdAt': '2026-11-30T22:00:00.001Z',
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

  for (final (type, changes, build)
      in <
        (String, Map<String, Object?>, Object Function(Map<String, Object?>))
      >[
        ('shulginRating', ratingChanges, ratingFrom),
        ('timedNote', noteChanges, noteFrom),
        ('customSubstance', substanceChanges, substanceFrom),
        ('customUnit', unitChanges, unitFrom),
      ]) {
    group('$type reference cases', () => referenceCases(type, build));
    group(type, () => valueEquality(type, changes, build));
  }

  group('timedNoteColors reference cases', () {
    final cases = (fixture['timedNoteColors']! as Map)['cases']! as List;
    for (final json in cases.cast<Map<String, Object?>>()) {
      test(json['name']! as String, () {
        final base = (fixture['timedNote']! as Map)['base']! as Map;
        final note = noteFrom({
          ...base.cast<String, Object?>(),
          'colorArgb': json['colorArgb'],
        });
        expect(note.hasColor, json['hasColor']);
      });
    }
  });

  group('ShulginOption', () {
    test('stores every option under its schema v1 name, in scale order', () {
      expect(ShulginOption.values.map((o) => o.storedName), [
        'minus',
        'plus_minus',
        'plus',
        'two_plus',
        'three_plus',
        'four_plus',
      ]);
      for (final option in ShulginOption.values) {
        expect(ShulginOption.parse(option.storedName), option);
      }
    });

    test('parses nothing else', () {
      for (final name in ['', 'Plus', 'five_plus', ' plus']) {
        expect(ShulginOption.parse(name), isNull);
      }
    });
  });

  group('defaults', () {
    test('a timed note is shown on the timeline', () {
      final note = TimedNote(
        id: '019ad2a0-0000-7000-8000-0000000000b1',
        experienceId: '019ad2a0-0000-7000-8000-0000000000e1',
        at: DateTime.utc(2026),
        text: '',
        colorArgb: 0,
      );
      expect(note.showInTimeline, isTrue);
    });

    test('a custom substance has no description', () {
      final substance = CustomSubstance(
        id: '019ad2a0-0000-7000-8000-0000000000d1',
        name: 'Kava',
        units: 'g',
      );
      expect(substance.description, '');
    });

    test('a custom unit has an unknown dose, not estimated nor archived', () {
      final unit = CustomUnit(
        id: '019ad2a0-0000-7000-8000-0000000000c1',
        substanceRef: 'MDMA',
        name: 'pill',
        unit: 'pill',
        createdAt: DateTime.utc(2026),
      );
      expect(
        (unit.dosePerUnit, unit.isEstimate, unit.archived),
        (null, false, false),
      );
    });

    test('a custom unit refuses a dose per unit that is not finite', () {
      expect(
        () => CustomUnit(
          id: '019ad2a0-0000-7000-8000-0000000000c1',
          substanceRef: 'MDMA',
          name: 'pill',
          unit: 'pill',
          createdAt: DateTime.utc(2026),
          dosePerUnit: double.infinity,
        ),
        throwsA(
          isA<ArgumentError>().having((e) => e.name, 'name', 'dosePerUnit'),
        ),
      );
    });
  });
}
