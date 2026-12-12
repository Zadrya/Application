// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/features/journal/domain/experience_grouping.dart';
import 'package:zadrya/features/settings/data/settings_repository.dart';

import '../../journal/data/journal_test_support.dart';

void main() {
  late AppDatabase db;
  late SettingsRepository repository;

  setUp(() {
    db = openTestDatabase();
    repository = SettingsRepository(db);
  });

  tearDown(() => db.close());

  Future<void> store(String key, String json) => db
      .into(db.settings)
      .insertOnConflictUpdate(SettingsCompanion.insert(key: key, value: json));

  Future<String?> stored(String key) async => (await (db.select(
    db.settings,
  )..where((s) => s.key.equals(key))).getSingleOrNull())?.value;

  group('defaults', () {
    test('every key reads its default when nothing is stored', () async {
      expect(
        await repository.read(SettingKey.groupingWindow),
        const SettingRead(Duration(hours: 12), SettingSource.absent),
      );
      expect(SettingKey.groupingWindow.defaultValue, defaultGroupingWindow);
      expect(
        await repository.read(SettingKey.hideSubstanceNames),
        const SettingRead(false, SettingSource.absent),
      );
      expect(
        await repository.read(SettingKey.timelineTimeMode),
        const SettingRead(TimelineTimeMode.clock, SettingSource.absent),
      );
      expect(
        await repository.read(SettingKey.journalView),
        const SettingRead(JournalView.list, SettingSource.absent),
      );
      expect(await repository.groupingWindow(), const Duration(hours: 12));
    });

    test('the keys are the documented ones', () {
      expect(
        [
          SettingKey.groupingWindow.name,
          SettingKey.hideSubstanceNames.name,
          SettingKey.timelineTimeMode.name,
          SettingKey.journalView.name,
        ],
        [
          'journal.groupingWindowMinutes',
          'privacy.hideSubstanceNames',
          'timeline.timeMode',
          'journal.view',
        ],
      );
    });
  });

  group('theme and language (ADR 0029)', () {
    test('default to the system and use the documented keys', () async {
      expect(
        await repository.read(SettingKey.themePreference),
        const SettingRead(ThemePreference.system, SettingSource.absent),
      );
      expect(
        await repository.read(SettingKey.languagePreference),
        const SettingRead(LanguagePreference.system, SettingSource.absent),
      );
      expect(SettingKey.themePreference.name, 'appearance.themeMode');
      expect(SettingKey.languagePreference.name, 'appearance.language');
    });

    test('store their names and read them back', () async {
      await repository.write(SettingKey.themePreference, ThemePreference.dark);
      await repository.write(
        SettingKey.languagePreference,
        LanguagePreference.es,
      );
      expect(await stored('appearance.themeMode'), '"dark"');
      expect(await stored('appearance.language'), '"es"');
      expect(
        await repository.read(SettingKey.languagePreference),
        const SettingRead(LanguagePreference.es, SettingSource.stored),
      );
    });

    test('an unknown stored value reads as the system default', () async {
      await store('appearance.themeMode', '"sepia"');
      await store('appearance.language', '"fr"');
      expect(
        await repository.read(SettingKey.themePreference),
        const SettingRead(ThemePreference.system, SettingSource.invalid),
      );
      expect(
        await repository.read(SettingKey.languagePreference),
        const SettingRead(LanguagePreference.system, SettingSource.invalid),
      );
      expect(await stored('appearance.language'), '"fr"');
    });
  });

  group('dataset updates (ADR 0046)', () {
    test('are off by default under the documented key', () async {
      expect(SettingKey.datasetUpdatesEnabled.name, 'dataset.updates.enabled');
      expect(
        await repository.read(SettingKey.datasetUpdatesEnabled),
        const SettingRead(false, SettingSource.absent),
      );
    });

    test('store a JSON boolean and read it back', () async {
      await repository.write(SettingKey.datasetUpdatesEnabled, true);
      expect(await stored('dataset.updates.enabled'), 'true');
      expect(
        await repository.read(SettingKey.datasetUpdatesEnabled),
        const SettingRead(true, SettingSource.stored),
      );
      await repository.write(SettingKey.datasetUpdatesEnabled, false);
      expect(await stored('dataset.updates.enabled'), 'false');
    });

    test('anything but a JSON boolean reads as off', () async {
      for (final json in ['"true"', '1', 'null', '[true]', '{}']) {
        await store('dataset.updates.enabled', json);
        expect(
          await repository.read(SettingKey.datasetUpdatesEnabled),
          const SettingRead(false, SettingSource.invalid),
          reason: json,
        );
      }
    });
  });

  group('writes', () {
    test('store JSON and read back', () async {
      await repository.write(
        SettingKey.groupingWindow,
        const Duration(hours: 4),
      );
      await repository.write(SettingKey.hideSubstanceNames, true);
      await repository.write(
        SettingKey.timelineTimeMode,
        TimelineTimeMode.relative,
      );
      await repository.write(SettingKey.journalView, JournalView.calendar);
      expect(await stored('journal.groupingWindowMinutes'), '240');
      expect(await stored('privacy.hideSubstanceNames'), 'true');
      expect(await stored('timeline.timeMode'), '"relative"');
      expect(await stored('journal.view'), '"calendar"');
      expect(
        await repository.read(SettingKey.groupingWindow),
        const SettingRead(Duration(hours: 4), SettingSource.stored),
      );
      expect(await repository.groupingWindow(), const Duration(hours: 4));
    });

    test('the window goes from zero to 72 h, in whole minutes', () async {
      for (final window in [Duration.zero, const Duration(hours: 72)]) {
        await repository.write(SettingKey.groupingWindow, window);
        expect(await repository.groupingWindow(), window);
      }
      for (final window in [
        const Duration(hours: 72, minutes: 1),
        const Duration(minutes: -1),
        const Duration(seconds: 90),
      ]) {
        expect(
          () => repository.write(SettingKey.groupingWindow, window),
          throwsArgumentError,
          reason: '$window',
        );
      }
      expect(await stored('journal.groupingWindowMinutes'), '4320');
    });

    test('a watched setting emits each change', () async {
      final values = repository
          .watch(SettingKey.journalView)
          .map((read) => read.value);
      final expectation = expectLater(
        values,
        emitsInOrder([JournalView.list, JournalView.calendar]),
      );
      await pumpEventQueue();
      await repository.write(SettingKey.journalView, JournalView.calendar);
      await expectation;
    });
  });

  group('invalid stored values read as the default', () {
    final cases = <String, String>{
      'journal.groupingWindowMinutes': '"720"',
      'privacy.hideSubstanceNames': '1',
      'timeline.timeMode': '"Clock"',
      'journal.view': 'null',
    };
    for (final MapEntry(:key, :value) in cases.entries) {
      test('$key = $value', () async {
        await store(key, value);
        final read = switch (key) {
          'journal.groupingWindowMinutes' => await repository.read(
            SettingKey.groupingWindow,
          ),
          'privacy.hideSubstanceNames' => await repository.read(
            SettingKey.hideSubstanceNames,
          ),
          'timeline.timeMode' => await repository.read(
            SettingKey.timelineTimeMode,
          ),
          _ => await repository.read(SettingKey.journalView),
        };
        expect(read.source, SettingSource.invalid);
      });
    }

    test('a window out of range, or not whole minutes', () async {
      for (final json in ['4321', '-1', '720.5', '[]']) {
        await store('journal.groupingWindowMinutes', json);
        expect(
          await repository.read(SettingKey.groupingWindow),
          const SettingRead(Duration(hours: 12), SettingSource.invalid),
          reason: json,
        );
      }
    });

    test('text that is not JSON', () {
      expect(SettingKey.journalView.decode('list'), isNull);
    });

    test('the next write repairs it', () async {
      await store('journal.view', '"grid"');
      await repository.write(SettingKey.journalView, JournalView.list);
      expect(
        await repository.read(SettingKey.journalView),
        const SettingRead(JournalView.list, SettingSource.stored),
      );
    });
  });

  group('database errors keep only their type', () {
    final typed = isA<SettingsStorageException>()
        .having((e) => e.errorType, 'errorType', 'SqliteException')
        .having(
          (e) => '$e',
          'text',
          'SettingsStorageException(SqliteException)',
        );

    setUp(() => db.customStatement('DROP TABLE setting'));

    test('on read', () async {
      await expectLater(
        repository.read(SettingKey.journalView),
        throwsA(typed),
      );
      await expectLater(repository.groupingWindow(), throwsA(typed));
    });

    test('on write', () async {
      await expectLater(
        repository.write(SettingKey.hideSubstanceNames, true),
        throwsA(typed),
      );
    });

    test('on watch', () async {
      await expectLater(
        repository.watch(SettingKey.timelineTimeMode),
        emitsError(typed),
      );
    });

    test('an invalid value is still an ArgumentError', () {
      expect(
        () => repository.write(
          SettingKey.groupingWindow,
          const Duration(hours: 73),
        ),
        throwsArgumentError,
      );
    });
  });

  test('reads are equal by value', () {
    const a = SettingRead(true, SettingSource.stored);
    expect(a, const SettingRead(true, SettingSource.stored));
    expect(a.hashCode, const SettingRead(true, SettingSource.stored).hashCode);
    expect(a, isNot(const SettingRead(true, SettingSource.absent)));
    expect(a.toString(), 'SettingRead(true, stored)');
  });
}
