// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/features/dataset/domain/json_schema.dart';
import 'package:zadrya/features/dataset/domain/strict_json.dart';
import 'package:zadrya/features/reminders/domain/reminder.dart';
import 'package:zadrya/features/settings/data/settings_repository.dart';

import '../journal/data/journal_test_support.dart';

/// Keeps the export schema (docs/export/, ADR 0040) in step with the code:
/// every column of every user table of the Drift schema is a field of its
/// record, and `settings` holds exactly the values of `SettingKey`. A new
/// column, table or setting fails here until the schema, `formatVersion`
/// and the vectors follow (CLAUDE.md, Database).
void main() {
  const schemaPath = 'docs/export/zadrya-export-v1.schema.json';
  final document =
      parseStrictJson(File(schemaPath).readAsBytesSync())!
          as Map<String, Object?>;
  final schema = JsonSchema.fromJson(document);
  final defs = document[r'$defs']! as Map<String, Object?>;

  Set<String> fieldsOf(String def) =>
      ((defs[def]! as Map<String, Object?>)['properties']!
              as Map<String, Object?>)
          .keys
          .toSet();

  String camel(String snake) => snake.replaceAllMapped(
    RegExp('_([a-z])'),
    (m) => m.group(1)!.toUpperCase(),
  );

  // Each table: its record in the schema, the columns the nesting implies
  // (left out), and the nested lists the record adds.
  const exported = {
    'experience': (
      'experience',
      <String>{},
      {'ingestions', 'ratings', 'timedNotes'},
    ),
    'ingestion': ('ingestion', {'experienceId'}, <String>{}),
    'shulgin_rating': ('rating', {'experienceId'}, <String>{}),
    'timed_note': ('timedNote', {'experienceId'}, <String>{}),
    'custom_substance': ('customSubstance', <String>{}, <String>{}),
    'custom_unit': ('customUnit', <String>{}, <String>{}),
    'substance_color': ('substanceColor', <String>{}, <String>{}),
    'reminder': ('reminder', <String>{}, <String>{}),
  };
  // `setting` is exported through SettingKey (below); `dataset_state` is
  // device state, recorded only as datasetVersion (ADR 0040).
  const notAsRecords = {'setting', 'dataset_state'};

  test('every table is exported or deliberately left out', () {
    final db = openTestDatabase();
    addTearDown(db.close);
    final tables = db.allTables.map((t) => t.actualTableName).toSet();
    expect(tables, {...exported.keys, ...notAsRecords});
  });

  for (final MapEntry(key: table, value: (def, implied, nested))
      in exported.entries) {
    test('the $def record has exactly the columns of $table', () {
      final db = openTestDatabase();
      addTearDown(db.close);
      final info = db.allTables.singleWhere((t) => t.actualTableName == table);
      final columns = {for (final c in info.$columns) camel(c.$name)};
      expect(fieldsOf(def), columns.difference(implied).union(nested));
    });
  }

  test('the kinds of a reminder are the same in the app, the export schema and '
      'the check of the table', () async {
    final db = openTestDatabase();
    addTearDown(db.close);
    final kinds = [for (final kind in ReminderKind.values) kind.name];
    final record = defs['reminder']! as Map<String, Object?>;
    final properties = record['properties']! as Map<String, Object?>;
    expect(
      (properties['kind']! as Map<String, Object?>)['enum'],
      unorderedEquals(kinds),
    );
    final table = await db
        .customSelect("SELECT sql FROM sqlite_master WHERE name = 'reminder'")
        .getSingle();
    final check = RegExp(r'CHECK \(kind IN \(([^)]*)\)\)')
        .firstMatch(table.read<String>('sql'))!
        .group(1)!;
    expect(
      check.split(', '),
      unorderedEquals([for (final kind in kinds) "'$kind'"]),
    );
  });

  group('settings', () {
    // The source is read to count the declared keys: a new key fails here
    // until SettingKey.values lists it, or ofDevice when no export has it.
    final declared = RegExp(r'static const \w+ = SettingKey<')
        .allMatches(
          File('lib/features/settings/data/settings_repository.dart')
              .readAsStringSync(),
        )
        .length;
    const keys = SettingKey.values;
    final settings = defs['settings']! as Map<String, Object?>;
    final properties = settings['properties']! as Map<String, Object?>;

    test('the schema has exactly the keys of SettingKey', () {
      final all = [...keys, ...SettingKey.ofDevice];
      expect(all, hasLength(declared));
      expect(all.toSet(), hasLength(declared));
      expect(properties.keys.toSet(), {for (final k in keys) k.name});
    });

    Map<String, Object?> exportWith(String name, Object? value) => {
      'formatVersion': 1,
      'exportedAt': 0,
      'appVersion': '0.1.0',
      'datasetVersion': '1.0.0',
      'experiences': <Object?>[],
      'customSubstances': <Object?>[],
      'customUnits': <Object?>[],
      'substanceColors': <Object?>[],
      'reminders': <Object?>[],
      'settings': {name: value},
    };

    void expectEnum<T extends Enum>(SettingKey<T> key, List<T> values) {
      final allowed = (properties[key.name]! as Map<String, Object?>)['enum'];
      expect(allowed, [
        for (final v in values) parseStrictJsonText(key.encode(v)),
      ]);
    }

    test('enum settings allow exactly the values the app encodes', () {
      expectEnum(SettingKey.timelineTimeMode, TimelineTimeMode.values);
      expectEnum(SettingKey.journalView, JournalView.values);
      expectEnum(SettingKey.themePreference, ThemePreference.values);
      expectEnum(SettingKey.languagePreference, LanguagePreference.values);
    });

    test('the grouping window allows exactly what the key decodes', () {
      const key = SettingKey.groupingWindow;
      final max = SettingKey.maxGroupingWindow.inMinutes;
      for (final minutes in [-1, 0, 720, max, max + 1]) {
        final decodes = key.decode('$minutes') != null;
        expect(
          schema.isValid(exportWith(key.name, minutes)),
          decodes,
          reason: '$minutes minutes',
        );
      }
    });

    test('the privacy flag is a boolean', () {
      const key = SettingKey.hideSubstanceNames;
      expect(schema.isValid(exportWith(key.name, true)), isTrue);
      expect(schema.isValid(exportWith(key.name, 'true')), isFalse);
    });
  });
}
