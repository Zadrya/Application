// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:drift/drift.dart' show TableUpdate;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/features/onboarding/application/app_database_provider.dart';
import 'package:zadrya/features/settings/application/settings_providers.dart';
import 'package:zadrya/features/surfaces/application/name_visibility_provider.dart';

import '../../journal/data/journal_test_support.dart';
import '../../settings/settings_test_support.dart';
import 'provider_updates.dart';

const key = 'privacy.hideSubstanceNames';

void main() {
  late AppDatabase db;
  late ProviderContainer container;
  late ProviderUpdates updates;

  setUp(() {
    db = openTestDatabase();
    updates = ProviderUpdates();
    container = ProviderContainer(
      observers: [updates],
      overrides: [appDatabaseProvider.overrideWithValue(db)],
    );
  });

  tearDown(() async {
    container.dispose();
    await db.close();
  });

  /// Every value the provider gives, from the first one on.
  List<bool> listen() {
    final values = <bool>[];
    container.listen(
      substanceNamesVisibleProvider,
      (_, visible) => values.add(visible),
      fireImmediately: true,
    );
    return values;
  }

  /// Lets the setting's stream deliver what it has.
  Future<void> settled() => pumpEventQueue(times: 50);

  test('hidden until the setting is read, then visible by default', () async {
    final values = listen();
    expect(values, [false]);
    await settled();
    expect(values, [false, true]);
  });

  test('a stored false shows the names', () async {
    await storeSetting(db, key, 'false');
    final values = listen();
    await settled();
    expect(values, [false, true]);
  });

  for (final (name, json) in [
    ('a stored true', 'true'),
    ('a value of another type', '"yes"'),
    ('a null', 'null'),
    ('a number', '0'),
  ]) {
    test('$name never shows the names', () async {
      await storeSetting(db, key, json);
      final values = listen();
      await settled();
      expect(values, [false]);
    });
  }

  test('follows the switch', () async {
    final values = listen();
    await settled();
    final settings = container.read(settingsRepositoryProvider);
    await settings.write(SettingKey.hideSubstanceNames, true);
    await settled();
    expect(values, [false, true, false]);
    await settings.write(SettingKey.hideSubstanceNames, false);
    await settled();
    expect(values, [false, true, false, true]);
  });

  test('a read error hides the names, also after they were shown', () async {
    final values = listen();
    await settled();
    expect(values.last, isTrue);

    await db.customStatement('DROP TABLE setting');
    db.notifyUpdates({TableUpdate.onTable(db.settings)});
    await settled();
    expect(container.read(hideSubstanceNamesSettingProvider).hasError, isTrue);
    expect(values.last, isFalse);
  });

  // As the notification gateway listens to them.
  test(
    'a setting that cannot be read is not read in a loop',
    timeout: const Timeout(Duration(seconds: 30)),
    () async {
      await hideTable(db, 'setting');
      final values = listen();
      final decided = <bool>[];
      container.listen(
        substanceNamesDecidedProvider,
        (_, value) => decided.add(value),
        fireImmediately: true,
      );
      expect(await updates.during(updateWindow), lessThan(maxUpdates));
      expect(values, [false]);
      expect(decided.first, isFalse);

      await showTable(db, 'setting');
      db.notifyUpdates({TableUpdate.onTable(db.settings)});
      await settled();
      expect(values, [false, true]);
      expect(decided.last, isTrue);
    },
  );

  test('without an open database the names are hidden', () {
    final closed = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWith((ref) => throw StateError('closed')),
      ],
    );
    addTearDown(closed.dispose);
    closed.listen(substanceNamesVisibleProvider, (_, _) {});
    expect(closed.read(substanceNamesVisibleProvider), isFalse);
  });
}
