// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/features/backup/domain/export_document.dart';
import 'package:zadrya/features/backup/domain/export_document_codec.dart';
import 'package:zadrya/features/dataset/domain/json_schema.dart';
import 'package:zadrya/features/dataset/domain/strict_json.dart';
import 'package:zadrya/features/journal/domain/models/custom_substance.dart';
import 'package:zadrya/features/journal/domain/models/custom_unit.dart';
import 'package:zadrya/features/journal/domain/models/experience.dart';
import 'package:zadrya/features/journal/domain/models/ingestion.dart';
import 'package:zadrya/features/journal/domain/models/ingestion_route.dart';
import 'package:zadrya/features/journal/domain/models/shulgin_rating.dart';
import 'package:zadrya/features/journal/domain/models/timed_note.dart';

/// The export document against the sample exports of
/// test/fixtures/backup/samples/ (ADR 0040): every valid one is read and
/// written back to the same JSON, every invalid one is refused by the
/// schema with its one violation (a newer formatVersion before the schema),
/// and every refused one by the rule it breaks, at its path.
void main() {
  const samples = 'test/fixtures/backup/samples';
  final schema = JsonSchema.fromJson(
    parseStrictJson(
      File('docs/export/zadrya-export-v1.schema.json').readAsBytesSync(),
    ),
  );
  final index =
      parseStrictJson(File('$samples/samples.json').readAsBytesSync())!
          as Map<String, Object?>;
  List<Map<String, Object?>> cases(String group) =>
      (index[group]! as List<Object?>).cast<Map<String, Object?>>();
  List<int> bytesOf(Map<String, Object?> entry) =>
      File('$samples/${entry['file']}').readAsBytesSync();

  ExportDocument decode(List<int> bytes) =>
      decodeExportDocument(bytes, schema: schema);

  Matcher refusedWith(ExportRefusal refusal, [String? path]) => throwsA(
    isA<ExportDocumentException>()
        .having((e) => e.refusal, 'refusal', refusal)
        .having((e) => e.path, 'path', path ?? anything),
  );

  test('millions of violations give a bounded list', () {
    final json = {
      'formatVersion': 1,
      'experiences': List<Object?>.filled(2000000, 0),
    };
    expect(
      () => decodeExportDocumentJson(json, schema: schema),
      throwsA(
        isA<ExportDocumentException>()
            .having((e) => e.refusal, 'refusal', ExportRefusal.schemaInvalid)
            .having((e) => e.violations, 'violations', hasLength(10))
            .having((e) => e.path, 'path', r'$'),
      ),
    );
    // A oneOf would be judged in full whatever the limit (JsonSchema.validate).
    expect(
      File('docs/export/zadrya-export-v1.schema.json').readAsStringSync(),
      isNot(contains('oneOf')),
    );
  });

  group('valid samples', () {
    for (final entry in cases('valid')) {
      test('reads and writes back ${entry['name']}', () {
        final bytes = bytesOf(entry);
        final document = decode(bytes);
        final written = encodeExportDocument(document);
        expect(jsonEquals(written, parseStrictJson(bytes)), isTrue);
        expect(schema.validate(written), isEmpty);
        expect(decode(exportDocumentBytes(document)), document);
      });
    }
  });

  group('invalid samples', () {
    for (final entry in cases('invalid')) {
      test('refuses ${entry['name']}', () {
        if (entry['file'] == 'invalid/newer-format-version.json') {
          // formatVersion is read before the schema (ADR 0040, Versions).
          expect(
            () => decode(bytesOf(entry)),
            refusedWith(ExportRefusal.newerFormat, r'$.formatVersion'),
          );
          return;
        }
        expect(
          () => decode(bytesOf(entry)),
          throwsA(
            isA<ExportDocumentException>()
                .having(
                  (e) => e.refusal,
                  'refusal',
                  ExportRefusal.schemaInvalid,
                )
                .having((e) => e.path, 'path', entry['path'])
                .having(
                  (e) => [for (final v in e.violations) (v.path, v.keyword)],
                  'violations',
                  [(entry['path'], entry['keyword'])],
                ),
          ),
        );
      });
    }
  });

  group('refused samples', () {
    for (final entry in cases('refused')) {
      test('refuses ${entry['name']} with ${entry['expect']}', () {
        expect(
          () => decode(bytesOf(entry)),
          refusedWith(
            ExportRefusal.values.byName(entry['expect']! as String),
            entry['path']! as String,
          ),
        );
      });
    }
  });

  group('reading order', () {
    final minimal =
        parseStrictJson(File('$samples/valid/minimal.json').readAsBytesSync())!
            as Map<String, Object?>;
    List<int> withVersion(Object? version) =>
        utf8.encode(jsonEncode({...minimal, 'formatVersion': version}));

    test('refuses JSON the strict parser refuses', () {
      expect(
        () => decode(utf8.encode('{"formatVersion": 1, "formatVersion": 1}')),
        refusedWith(ExportRefusal.invalidJson),
      );
      expect(() => decode([0xff]), refusedWith(ExportRefusal.invalidJson));
    });

    test('a newer formatVersion is refused before the schema', () {
      expect(
        () => decode(utf8.encode('{"formatVersion": 2, "journal": []}')),
        refusedWith(ExportRefusal.newerFormat),
      );
    });

    test('other formatVersions are left to the schema', () {
      for (final version in [0, -1, 1.5, '2', null]) {
        expect(
          () => decode(withVersion(version)),
          refusedWith(ExportRefusal.schemaInvalid, r'$.formatVersion'),
          reason: '$version',
        );
      }
      expect(
        () => decode(utf8.encode('[]')),
        refusedWith(ExportRefusal.schemaInvalid, r'$'),
      );
    });
  });

  test('a refusal never carries a value of the document', () {
    const secret = 'Kratom at Secret Place';
    final document =
        parseStrictJson(
              File('$samples/valid/every-table.json').readAsBytesSync(),
            )!
            as Map<String, Object?>;
    final ingestion =
        (((document['experiences']! as List<Object?>).first!
                        as Map<String, Object?>)['ingestions']!
                    as List<Object?>)
                .first!
            as Map<String, Object?>;
    ingestion['tz'] = secret;
    Object? caught;
    try {
      decode(utf8.encode(jsonEncode(document)));
    } on ExportDocumentException catch (e) {
      caught = e;
    }
    final error = caught! as ExportDocumentException;
    expect(error.refusal, ExportRefusal.schemaInvalid);
    expect(error.violations, [
      (path: r'$.experiences[0].ingestions[0].tz', keyword: 'pattern'),
    ]);
    for (final text in [
      error.toString(),
      '${error.path}',
      '${error.violations}',
    ]) {
      expect(text, isNot(contains('Secret')));
    }
  });

  group('round trip', () {
    test('a document built in code reads back equal', () {
      final document = _everyField();
      final read = decode(exportDocumentBytes(document));
      expect(read, document);
      expect(read.hashCode, document.hashCode);
      expect(read.formatVersion, currentExportFormatVersion);
    });

    test('nulls are written out, never left out', () {
      final written = encodeExportDocument(_everyField());
      final experiences = written['experiences']! as List<Object?>;
      final ingestions =
          (experiences.first! as Map<String, Object?>)['ingestions']!
              as List<Object?>;
      final bare = ingestions.last! as Map<String, Object?>;
      for (final key in [
        'dose',
        'estimateDeviation',
        'endAt',
        'stomach',
        'consumerName',
        'customUnitId',
      ]) {
        expect(bare.containsKey(key), isTrue, reason: key);
        expect(bare[key], isNull, reason: key);
      }
    });
  });

  group('rules between records in other tables', () {
    final base = _everyField();
    ExportDocument copy({
      List<ExportedExperience>? experiences,
      List<CustomUnit>? customUnits,
      List<ExportedReminder>? reminders,
    }) => ExportDocument(
      exportedAt: base.exportedAt,
      appVersion: base.appVersion,
      datasetVersion: base.datasetVersion,
      experiences: experiences ?? base.experiences,
      customSubstances: base.customSubstances,
      customUnits: customUnits ?? base.customUnits,
      substanceColors: base.substanceColors,
      reminders: reminders ?? base.reminders,
      settings: base.settings,
    );

    test('the document built in code passes', () {
      expect(() => checkExportRules(base), returnsNormally);
    });

    test('a rating id repeated in another experience', () {
      final first = base.experiences.first;
      final other = ExportedExperience(
        _experience(_id(0xe2)),
        ratings: [
          ShulginRating(
            id: first.ratings.first.id,
            experienceId: _id(0xe2),
            at: _t(1),
            option: ShulginOption.plus,
          ),
        ],
      );
      expect(
        () => checkExportRules(copy(experiences: [first, other])),
        throwsA(
          isA<ExportDocumentException>()
              .having((e) => e.refusal, 'refusal', ExportRefusal.duplicateId)
              .having((e) => e.path, 'path', r'$.experiences[1].ratings[0].id'),
        ),
      );
    });

    test('a timed note id repeated', () {
      final first = base.experiences.first;
      final note = first.timedNotes.first;
      final twice = ExportedExperience(
        first.experience,
        ingestions: first.ingestions,
        ratings: first.ratings,
        timedNotes: [note, note],
      );
      expect(
        () => checkExportRules(copy(experiences: [twice])),
        refusedWith(
          ExportRefusal.duplicateId,
          r'$.experiences[0].timedNotes[1].id',
        ),
      );
    });

    test('a custom unit id repeated', () {
      final unit = base.customUnits.first;
      expect(
        () => checkExportRules(copy(customUnits: [unit, unit])),
        refusedWith(ExportRefusal.duplicateId, r'$.customUnits[1].id'),
      );
    });

    test('a reminder id repeated', () {
      final reminder = base.reminders.first;
      expect(
        () => checkExportRules(copy(reminders: [reminder, reminder])),
        refusedWith(ExportRefusal.duplicateId, r'$.reminders[1].id'),
      );
    });
  });

  group('value types', () {
    test('the document checks its instant and versions', () {
      ExportDocument make({DateTime? at, String app = '1.2.3'}) =>
          ExportDocument(
            exportedAt: at ?? _t(0),
            appVersion: app,
            datasetVersion: '1.0.0',
          );
      expect(make().settings, isEmpty);
      expect(() => make(at: DateTime(2026)), throwsArgumentError);
      expect(() => make(app: '1.2'), throwsArgumentError);
      expect(() => make(app: '01.2.3'), throwsArgumentError);
    });

    test('nested records belong to their experience', () {
      final experience = _experience(_id(0xe1));
      final elsewhere = _id(0xe2);
      expect(
        () => ExportedExperience(
          experience,
          ingestions: [_ingestion(_id(1), elsewhere)],
        ),
        throwsArgumentError,
      );
      expect(
        () => ExportedExperience(
          experience,
          ratings: [
            ShulginRating(
              id: _id(2),
              experienceId: elsewhere,
              at: _t(0),
              option: ShulginOption.plus,
            ),
          ],
        ),
        throwsArgumentError,
      );
      expect(
        () => ExportedExperience(
          experience,
          timedNotes: [
            TimedNote(
              id: _id(3),
              experienceId: elsewhere,
              at: _t(0),
              text: '',
              colorArgb: 0,
            ),
          ],
        ),
        throwsArgumentError,
      );
    });

    test('a substance color needs a substance and a 32-bit color', () {
      expect(
        () => ExportedSubstanceColor(substanceRef: ' ', colorArgb: 0),
        throwsArgumentError,
      );
      expect(
        () => ExportedSubstanceColor(substanceRef: 'MDMA', colorArgb: -1),
        throwsArgumentError,
      );
    });

    test('a reminder needs a UUIDv7 and JSON objects', () {
      ExportedReminder make({
        String? id,
        Map<String, Object?> schedule = const {},
      }) => ExportedReminder(
        id: id ?? _id(0xd1),
        kind: ReminderKind.redose,
        enabled: true,
        schedule: schedule,
        params: const {},
      );
      expect(() => make(id: 'reminder'), throwsArgumentError);
      expect(() => make(schedule: {'at': double.nan}), throwsArgumentError);
      expect(() => make(schedule: {'at': DateTime(2026)}), throwsArgumentError);
      final reminder = make(
        schedule: {
          'times': [1, 2.5, 'x', true, null],
          'nested': {'a': 1},
        },
      );
      expect(
        () => (reminder.schedule['times']! as List<Object?>).add(3),
        throwsUnsupportedError,
      );
      expect(ReminderKind.parse('redose'), ReminderKind.redose);
      expect(ReminderKind.parse('sleep'), isNull);
    });

    test('JSON equality and hash ignore key order and int or double', () {
      expect(jsonEquals({'a': 1, 'b': 2}, {'b': 2, 'a': 1.0}), isTrue);
      expect(jsonHash({'a': 1, 'b': 2}), jsonHash({'b': 2, 'a': 1.0}));
      expect(jsonEquals([1, 2], [1, 2]), isTrue);
      expect(jsonEquals([1, 2], [2, 1]), isFalse);
      expect(jsonEquals([1], [1, 2]), isFalse);
      expect(jsonEquals({'a': 1}, {'b': 1}), isFalse);
      expect(jsonEquals({'a': 1}, [1]), isFalse);
    });

    test('documents differ in each list', () {
      final base = _everyField();
      final other = ExportDocument(
        exportedAt: base.exportedAt,
        appVersion: base.appVersion,
        datasetVersion: base.datasetVersion,
      );
      expect(base == other, isFalse);
      expect(base.experiences.first == base.experiences.first, isTrue);
      expect(
        base.experiences.first ==
            ExportedExperience(base.experiences.first.experience),
        isFalse,
      );
      expect(
        base.substanceColors.first.hashCode,
        ExportedSubstanceColor(
          substanceRef: base.substanceColors.first.substanceRef,
          colorArgb: base.substanceColors.first.colorArgb,
        ).hashCode,
      );
    });

    test('the refusal names its reason and path only', () {
      expect(
        const ExportDocumentException(
          ExportRefusal.duplicateId,
          path: r'$.reminders[1].id',
        ).toString(),
        r'ExportDocumentException(duplicateId at $.reminders[1].id)',
      );
      expect(
        const ExportDocumentException(ExportRefusal.invalidJson).toString(),
        'ExportDocumentException(invalidJson)',
      );
    });
  });
}

String _id(int n) =>
    '019ad2a0-0000-7000-8000-${n.toRadixString(16).padLeft(12, '0')}';

DateTime _t(int minutes) => DateTime.fromMillisecondsSinceEpoch(
  1764540900000 + minutes * 60000,
  isUtc: true,
);

Experience _experience(String id) =>
    Experience(id: id, createdAt: _t(0), sortAt: _t(0));

Ingestion _ingestion(String id, String experienceId) => Ingestion(
  id: id,
  experienceId: experienceId,
  substanceRef: 'Caffeine',
  route: IngestionRoute.parse('oral'),
  units: 'mg',
  startAt: _t(5),
  zoneId: 'UTC',
);

/// A document with every table and every optional field used once.
ExportDocument _everyField() {
  final experienceId = _id(0xe1);
  final substance = _id(0xc5);
  final unit = _id(0xc0);
  return ExportDocument(
    exportedAt: _t(600),
    appVersion: '0.1.0',
    datasetVersion: '1.0.0',
    experiences: [
      ExportedExperience(
        Experience(
          id: experienceId,
          title: 'Night',
          locationText: 'Home',
          notes: 'Notes',
          isFavorite: true,
          createdAt: _t(0),
          sortAt: _t(5),
        ),
        ingestions: [
          Ingestion(
            id: _id(1),
            experienceId: experienceId,
            substanceRef: substance,
            route: IngestionRoute.parse('nasal spray'),
            dose: 2.5,
            units: 'spray',
            isEstimate: true,
            estimateDeviation: 0.5,
            startAt: _t(5),
            endAt: _t(20),
            zoneId: 'Europe/Madrid',
            stomach: 'full',
            consumerName: 'Álex',
            notes: 'Shared',
            isPlanned: true,
            customUnitId: unit,
          ),
          _ingestion(_id(2), experienceId),
        ],
        ratings: [
          ShulginRating(
            id: _id(0xa1),
            experienceId: experienceId,
            at: _t(30),
            option: ShulginOption.parse('four_plus')!,
          ),
        ],
        timedNotes: [
          TimedNote(
            id: _id(0xb1),
            experienceId: experienceId,
            at: _t(40),
            text: 'Warm',
            colorArgb: 0xFFFFFFFF,
            showInTimeline: false,
          ),
        ],
      ),
    ],
    customSubstances: [
      CustomSubstance(
        id: substance,
        name: 'Saline',
        units: 'spray',
        description: 'Placeholder',
      ),
    ],
    customUnits: [
      CustomUnit(
        id: unit,
        substanceRef: substance,
        name: 'one spray',
        unit: 'spray',
        dosePerUnit: 0.1,
        isEstimate: true,
        archived: true,
        createdAt: _t(-10),
      ),
    ],
    substanceColors: [
      ExportedSubstanceColor(substanceRef: substance, colorArgb: 0xff00ff00),
    ],
    reminders: [
      ExportedReminder(
        id: _id(0xd1),
        kind: ReminderKind.hydration,
        enabled: true,
        schedule: const {'everyMinutes': 60},
        params: const {
          'amounts': [250, 500],
        },
      ),
    ],
    settings: const {
      'journal.groupingWindowMinutes': 720,
      'appearance.language': 'es',
    },
  );
}
