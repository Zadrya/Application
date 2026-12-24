// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/core/time/clock.dart';
import 'package:zadrya/features/backup/data/journal_snapshot.dart';
import 'package:zadrya/features/backup/domain/export_document.dart';
import 'package:zadrya/features/backup/domain/export_document_codec.dart';
import 'package:zadrya/features/dataset/domain/json_schema.dart';
import 'package:zadrya/features/dataset/domain/strict_json.dart';
import 'package:zadrya/features/journal/data/row_mapping.dart';
import 'package:zadrya/features/journal/domain/models/custom_substance.dart';
import 'package:zadrya/features/journal/domain/models/custom_unit.dart';
import 'package:zadrya/features/journal/domain/models/experience.dart';
import 'package:zadrya/features/journal/domain/models/ingestion.dart';
import 'package:zadrya/features/journal/domain/models/ingestion_route.dart';
import 'package:zadrya/features/journal/domain/models/shulgin_rating.dart';
import 'package:zadrya/features/journal/domain/models/timed_note.dart';
import 'package:zadrya/features/reminders/data/reminder_mapping.dart';
import 'package:zadrya/features/reminders/domain/reminder.dart';
import 'package:zadrya/features/settings/data/settings_repository.dart';

import '../../journal/data/journal_test_support.dart';

/// The export's read of the journal (UC-11, ADR 0040): every table in one
/// transaction, the settings that decode, and a refusal with counts when a
/// row cannot be read as stored.
void main() {
  final schema = JsonSchema.fromJson(
    parseStrictJson(
      File('docs/export/zadrya-export-v1.schema.json').readAsBytesSync(),
    ),
  );
  final now = DateTime.utc(2026, 12, 12, 10);
  late AppDatabase db;

  setUp(() => db = openTestDatabase());
  tearDown(() => db.close());

  Future<ExportDocument> snapshot() => readJournalSnapshot(
    db,
    appVersion: '0.1.0',
    datasetVersion: '1.2.3',
    clock: FixedClock(now),
  );

  Matcher unreadable(Map<String, int> counts) => throwsA(
    isA<JournalSnapshotException>().having(
      (e) => e.unreadableRows,
      'unreadableRows',
      counts,
    ),
  );

  test('an empty journal', () async {
    final document = await snapshot();
    expect(
      document,
      ExportDocument(
        exportedAt: now,
        appVersion: '0.1.0',
        datasetVersion: '1.2.3',
      ),
    );
    expect(schema.validate(encodeExportDocument(document)), isEmpty);
  });

  test('every table filled', () async {
    final expected = await _seed(db);
    final document = await snapshot();
    expect(document, expected(now));
  });

  test(
    'the snapshot of a seeded journal passes the schema and reads back',
    () async {
      await _seed(db);
      final document = await snapshot();
      final written = encodeExportDocument(document);
      expect(schema.validate(written), isEmpty);
      expect(
        decodeExportDocument(exportDocumentBytes(document), schema: schema),
        document,
      );
    },
  );

  test('interleaved rows go to their own experience, in time order and then '
      'by id', () async {
    final first = _id(0xe1);
    final second = _id(0xe2);
    final empty = _id(0xe3);
    // The latest experience comes first in the table, last in the document.
    await insertRawExperience(db, empty, sortAt: 3);
    await insertRawExperience(db, second, sortAt: 2);
    await insertRawExperience(db, first, sortAt: 1);
    // (id, experience, minute), inserted out of order.
    final rows = [
      (6, second, 20),
      (5, first, 20),
      (4, second, 10),
      (3, first, 10),
      (2, second, 10),
      (1, first, 30),
    ];
    for (final (n, experience, minute) in rows) {
      await insertRawIngestion(
        db,
        id: _id(n),
        experienceId: experience,
        startAt: minute * 60000,
      );
      final at = DateTime.fromMillisecondsSinceEpoch(
        minute * 60000,
        isUtc: true,
      );
      await db
          .into(db.shulginRatings)
          .insert(
            ratingToRow(
              ShulginRating(
                id: _id(0xa0 + n),
                experienceId: experience,
                at: at,
                option: ShulginOption.parse('plus')!,
              ),
            ),
          );
      await db
          .into(db.timedNotes)
          .insert(
            timedNoteToRow(
              TimedNote(
                id: _id(0xb0 + n),
                experienceId: experience,
                at: at,
                text: 'Note $n',
                colorArgb: 0xFFFFFFFF,
              ),
            ),
          );
    }

    final records = (await snapshot()).experiences;
    expect([for (final r in records) r.experience.id], [first, second, empty]);
    const order = [
      [3, 5, 1],
      [2, 4, 6],
      <int>[],
    ];
    expect(
      [for (final r in records) r.ingestions.map((i) => i.id).toList()],
      [for (final ns in order) ns.map(_id).toList()],
    );
    expect(
      [for (final r in records) r.ratings.map((x) => x.id).toList()],
      [for (final ns in order) ns.map((n) => _id(0xa0 + n)).toList()],
    );
    expect(
      [for (final r in records) r.timedNotes.map((x) => x.id).toList()],
      [for (final ns in order) ns.map((n) => _id(0xb0 + n)).toList()],
    );
  });

  test('rows whose experience does not exist refuse the export', () async {
    await _seed(db);
    final gone = _id(0xe9);
    // Foreign keys stop such rows in the app: only a damaged database has
    // them.
    await db.customStatement('PRAGMA foreign_keys = OFF');
    await insertRawIngestion(db, id: _id(9), experienceId: gone);
    await db
        .into(db.shulginRatings)
        .insert(
          ratingToRow(
            ShulginRating(
              id: _id(0xa9),
              experienceId: gone,
              at: _t(0),
              option: ShulginOption.parse('plus')!,
            ),
          ),
        );
    await db
        .into(db.timedNotes)
        .insert(
          timedNoteToRow(
            TimedNote(
              id: _id(0xb9),
              experienceId: gone,
              at: _t(0),
              text: 'Lost',
              colorArgb: 0xFFFFFFFF,
            ),
          ),
        );
    await insertRawIngestion(db, id: _id(10), experienceId: gone);
    // Unreadable as well: still one row, counted once.
    await insertRawIngestion(
      db,
      id: _id(11),
      experienceId: gone,
      tz: 'Mars/Olympus Mons',
    );
    await expectLater(
      snapshot(),
      unreadable({'ingestion': 3, 'shulgin_rating': 1, 'timed_note': 1}),
    );
  });

  test('a skipped experience is counted, not its readable rows', () async {
    // An instant no DateTime holds: the row is there, but cannot be read.
    await insertRawExperience(db, _id(0xe1), createdAt: 8640000000000001);
    await insertRawIngestion(db, id: _id(1), experienceId: _id(0xe1));
    await expectLater(snapshot(), unreadable({'experience': 1}));
  });

  test('settings: only stored values that decode, written again', () async {
    Future<void> store(String key, String value) => db
        .into(db.settings)
        .insertOnConflictUpdate(
          SettingsCompanion.insert(key: key, value: value),
        );
    await store(SettingKey.groupingWindow.name, '99999');
    await store(SettingKey.hideSubstanceNames.name, '"yes"');
    await store(SettingKey.journalView.name, ' "calendar" ');
    await store(SettingKey.languagePreference.name, '"es"');
    await store('onboarding.completed', 'true');
    for (final key in SettingKey.ofDevice) {
      await store(key.name, 'true');
    }
    final document = await snapshot();
    expect(document.settings, {
      // Names are hidden while the value cannot be understood (ADR 0052).
      'privacy.hideSubstanceNames': true,
      'journal.view': 'calendar',
      'appearance.language': 'es',
    });
  });

  test('settings: names are written as hidden only when they are', () async {
    const key = SettingKey.hideSubstanceNames;
    Future<Object?> exported(String value) async {
      await db
          .into(db.settings)
          .insertOnConflictUpdate(
            SettingsCompanion.insert(key: key.name, value: value),
          );
      return (await snapshot()).settings[key.name];
    }

    expect((await snapshot()).settings, isEmpty);
    expect(await exported('false'), isFalse);
    for (final value in ['true', '"yes"', '0', 'null']) {
      expect(await exported(value), isTrue, reason: value);
    }
  });

  group('rows the journal cannot read as stored refuse the export', () {
    test('a zone read as UTC', () async {
      await insertRawExperience(db, _id(0xe1));
      await insertRawIngestion(
        db,
        id: _id(1),
        experienceId: _id(0xe1),
        tz: 'Mars/Olympus Mons',
      );
      await expectLater(snapshot(), unreadable({'ingestion': 1}));
    });

    test('a skipped experience and its ingestion', () async {
      final upper = _id(0xe1).toUpperCase();
      await insertRawExperience(db, upper);
      await insertRawIngestion(db, id: _id(1), experienceId: upper);
      await insertRawIngestion(db, id: _id(2), experienceId: upper);
      final error = await snapshot().then<Object?>(
        (_) => null,
        onError: (Object e) => e,
      );
      expect(error, isA<JournalSnapshotException>());
      final counts = error! as JournalSnapshotException;
      expect(counts.unreadableRows, {'experience': 1, 'ingestion': 2});
      expect(counts.total, 3);
      expect(counts.toString(), contains('ingestion: 2'));
    });

    test('a color and reminders the export cannot hold', () async {
      await db
          .into(db.substanceColors)
          .insert(
            SubstanceColorsCompanion.insert(substanceRef: ' ', colorArgb: 0),
          );
      Future<void> reminder(int n, String kind, String schedule) => db
          .into(db.reminders)
          .insert(
            RemindersCompanion.insert(
              id: _id(n),
              kind: kind,
              schedule: schedule,
              params: '{}',
            ),
          );
      await reminder(0xd1, 'hydration', '[]');
      await reminder(0xd2, 'redose', '{"a": 1, "a": 2}');
      await reminder(0xd3, 'redose', '{}');
      await reminder(0xd4, 'hydration', '{"everyMinutes": 5}');
      await db.customStatement(
        "UPDATE reminder SET id = upper(id) WHERE id = '${_id(0xd3)}'",
      );
      await expectLater(
        snapshot(),
        unreadable({'substance_color': 1, 'reminder': 4}),
      );
    });
  });

  test('a color whose custom substance is gone is left out', () async {
    final expected = await _seed(db);
    await db
        .into(db.substanceColors)
        .insert(
          SubstanceColorsCompanion.insert(
            substanceRef: _id(0xc6),
            colorArgb: 0,
          ),
        );
    expect(await snapshot(), expected(now));
  });

  test(
    'a frequency alert whose custom substance is gone is left out',
    () async {
      final expected = await _seed(db);
      await db
          .into(db.reminders)
          .insert(
            reminderToRow(
              FrequencyAlert(
                id: _id(0xd2),
                substanceRef: _id(0xc6),
                uses: 3,
                windowDays: 30,
              ),
            ),
          );
      expect(await snapshot(), expected(now));
    },
  );

  test('rows that break a rule of the format refuse the export', () async {
    await insertRawExperience(db, _id(0xe1));
    await insertRawIngestion(
      db,
      id: _id(1),
      experienceId: _id(0xe1),
      substanceRef: _id(0xc6),
    );
    await expectLater(
      snapshot(),
      throwsA(
        isA<ExportDocumentException>()
            .having(
              (e) => e.refusal,
              'refusal',
              ExportRefusal.unknownCustomSubstance,
            )
            .having(
              (e) => e.path,
              'path',
              r'$.experiences[0].ingestions[0].substanceRef',
            ),
      ),
    );
  });
}

String _id(int n) =>
    '019ad2a0-0000-7000-8000-${n.toRadixString(16).padLeft(12, '0')}';

DateTime _t(int minutes) => DateTime.fromMillisecondsSinceEpoch(
  1764540900000 + minutes * 60000,
  isUtc: true,
);

/// Fills every user table and every setting, and returns the document the
/// snapshot should give at an instant.
Future<ExportDocument Function(DateTime)> _seed(AppDatabase db) async {
  final first = _id(0xe1);
  final second = _id(0xe2);
  final substance = _id(0xc5);
  final unit = _id(0xc0);
  final experiences = [
    Experience(
      id: first,
      title: 'Night',
      locationText: 'Home',
      notes: 'Water',
      isFavorite: true,
      createdAt: _t(0),
      sortAt: _t(5),
    ),
    Experience(id: second, createdAt: _t(100), sortAt: _t(100)),
  ];
  final customSubstance = CustomSubstance(
    id: substance,
    name: 'Saline',
    units: 'spray',
  );
  final customUnit = CustomUnit(
    id: unit,
    substanceRef: substance,
    name: 'one spray',
    unit: 'spray',
    dosePerUnit: 0.5,
    createdAt: _t(-5),
  );
  final ingestions = [
    Ingestion(
      id: _id(1),
      experienceId: first,
      substanceRef: 'MDMA',
      route: IngestionRoute.parse('oral'),
      dose: 100,
      units: 'mg',
      isEstimate: true,
      estimateDeviation: 10,
      startAt: _t(5),
      zoneId: 'Europe/Madrid',
      stomach: 'empty',
    ),
    Ingestion(
      id: _id(2),
      experienceId: first,
      substanceRef: substance,
      route: IngestionRoute.parse('nasal spray'),
      dose: 2,
      units: 'spray',
      startAt: _t(60),
      endAt: _t(75),
      zoneId: 'UTC',
      consumerName: 'Álex',
      customUnitId: unit,
    ),
    Ingestion(
      id: _id(3),
      experienceId: second,
      substanceRef: 'Caffeine',
      route: IngestionRoute.parse('oral'),
      units: 'mg',
      startAt: _t(100),
      zoneId: 'UTC',
      isPlanned: true,
    ),
  ];
  final rating = ShulginRating(
    id: _id(0xa1),
    experienceId: first,
    at: _t(30),
    option: ShulginOption.parse('two_plus')!,
  );
  final note = TimedNote(
    id: _id(0xb1),
    experienceId: first,
    at: _t(40),
    text: 'Warm',
    colorArgb: 0xFFFFFFFF,
  );
  final color = ExportedSubstanceColor(
    substanceRef: substance,
    colorArgb: 0xff00ff00,
  );
  final reminder = HydrationReminder(id: _id(0xd1));

  await db.batch((b) {
    b
      ..insertAll(db.experiences, experiences.map(experienceToRow))
      ..insert(db.customSubstances, customSubstanceToRow(customSubstance))
      ..insert(db.customUnits, customUnitToRow(customUnit))
      ..insertAll(db.ingestions, ingestions.map(ingestionToRow))
      ..insert(db.shulginRatings, ratingToRow(rating))
      ..insert(db.timedNotes, timedNoteToRow(note))
      ..insert(
        db.substanceColors,
        SubstanceColorsCompanion.insert(
          substanceRef: color.substanceRef,
          colorArgb: color.colorArgb,
        ),
      )
      ..insert(
        db.reminders,
        RemindersCompanion.insert(
          id: reminder.id,
          kind: reminder.kind.name,
          enabled: Value(reminder.enabled),
          schedule: '{"everyMinutes": 60}',
          params: '{}',
        ),
      );
  });
  final settings = SettingsRepository(db);
  await settings.write(SettingKey.groupingWindow, const Duration(hours: 6));
  await settings.write(SettingKey.hideSubstanceNames, true);
  await settings.write(SettingKey.timelineTimeMode, TimelineTimeMode.relative);
  await settings.write(SettingKey.journalView, JournalView.calendar);
  await settings.write(SettingKey.themePreference, ThemePreference.dark);
  await settings.write(SettingKey.languagePreference, LanguagePreference.es);
  await settings.write(SettingKey.datasetUpdatesEnabled, true);

  ExportDocument expected(DateTime exportedAt) => ExportDocument(
    exportedAt: exportedAt,
    appVersion: '0.1.0',
    datasetVersion: '1.2.3',
    experiences: [
      ExportedExperience(
        experiences.first,
        ingestions: ingestions.take(2),
        ratings: [rating],
        timedNotes: [note],
      ),
      ExportedExperience(experiences.last, ingestions: [ingestions.last]),
    ],
    customSubstances: [customSubstance],
    customUnits: [customUnit],
    substanceColors: [color],
    reminders: [reminder],
    settings: const {
      'journal.groupingWindowMinutes': 360,
      'privacy.hideSubstanceNames': true,
      'timeline.timeMode': 'relative',
      'journal.view': 'calendar',
      'appearance.themeMode': 'dark',
      'appearance.language': 'es',
      'dataset.updates.enabled': true,
    },
  );

  return expected;
}
