// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/core/database/database_exception.dart';
import 'package:zadrya/core/database/database_opener.dart';
import 'package:zadrya/core/database/encrypted_sqlite.dart';
import 'package:zadrya/core/database/uuid_v7.dart';
import 'package:zadrya/core/security/database_key.dart';
import 'package:zadrya/core/security/database_key_manager.dart';
import 'package:zadrya/core/security/key_store.dart';

import '../security/fake_key_store.dart';

void main() {
  late Directory dir;
  late File file;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('zadrya_open_');
    file = File('${dir.path}/zadrya.db');
  });

  tearDown(() => dir.deleteSync(recursive: true));

  DatabaseKeyManager managerWith(DatabaseKey? key) =>
      DatabaseKeyManager(FakeKeyStore(key: key));

  for (final inBackground in [true, false]) {
    final where = inBackground ? 'in the background' : 'on this isolate';

    test('creates schema v1 and keeps data across opens, $where', () async {
      final keys = managerWith(DatabaseKey.generate());
      final id = UuidV7().next();

      final first = await openAppDatabase(
        file: file,
        keys: keys,
        inBackground: inBackground,
      );
      await first.write(
        () => first
            .into(first.experiences)
            .insert(
              ExperiencesCompanion.insert(id: id, createdAt: 1, sortAt: 1),
            ),
      );
      await first.close();

      final second = await openAppDatabase(
        file: file,
        keys: keys,
        inBackground: inBackground,
      );
      addTearDown(second.close);
      final version = await second
          .customSelect('PRAGMA user_version')
          .getSingle();
      expect(version.read<int>('user_version'), 1);
      final rows = await second.select(second.experiences).get();
      expect(rows.single.id, id);

      final header = file.readAsBytesSync().sublist(0, 16);
      expect(header, isNot(ascii.encode('SQLite format 3\x00')));
    });
  }

  test('with no stored key it fails and creates no file', () async {
    await expectLater(
      openAppDatabase(file: file, keys: managerWith(null)),
      throwsA(isA<DatabaseKeyMissingException>()),
    );
    expect(file.existsSync(), isFalse);
  });

  test('when the key store fails it fails and creates no file', () async {
    final keys = DatabaseKeyManager(
      FakeKeyStore(fault: FakeKeyStoreFault.failRead),
    );
    await expectLater(
      openAppDatabase(file: file, keys: keys),
      throwsA(isA<KeyStoreReadException>()),
    );
    expect(file.existsSync(), isFalse);
  });

  test('with a wrong key it fails with a typed error', () async {
    final db = await openAppDatabase(
      file: file,
      keys: managerWith(DatabaseKey.generate()),
    );
    await db.close();

    await expectLater(
      openAppDatabase(file: file, keys: managerWith(DatabaseKey.generate())),
      throwsA(isA<DatabaseKeyRejectedException>()),
    );
  });

  test('refuses a database from a newer app and leaves it as it is', () async {
    final key = DatabaseKey.generate();
    final db = await openAppDatabase(file: file, keys: managerWith(key));
    await db.close();
    openEncryptedSqlite(file.path, key)
      ..execute('PRAGMA user_version = 2')
      ..close();

    await expectLater(
      openAppDatabase(file: file, keys: managerWith(key), inBackground: false),
      throwsA(isA<DatabaseTooNewException>()),
    );
    final raw = openEncryptedSqlite(file.path, key);
    addTearDown(raw.close);
    expect(raw.select('PRAGMA user_version').single.values.single, 2);
  });

  test(
    'a database from a newer app fails with its type in the background',
    () async {
      final key = DatabaseKey.generate();
      final db = await openAppDatabase(file: file, keys: managerWith(key));
      await db.close();
      openEncryptedSqlite(file.path, key)
        ..execute('PRAGMA user_version = 2')
        ..close();

      // Checked on the calling isolate, so the type survives.
      await expectLater(
        openAppDatabase(file: file, keys: managerWith(key)),
        throwsA(isA<DatabaseTooNewException>()),
      );
      final raw = openEncryptedSqlite(file.path, key);
      addTearDown(raw.close);
      expect(raw.select('PRAGMA user_version').single.values.single, 2);
    },
  );

  test('the background connection has foreign keys on', () async {
    final db = await openAppDatabase(
      file: file,
      keys: managerWith(DatabaseKey.generate()),
    );
    addTearDown(db.close);
    final row = await db.customSelect('PRAGMA foreign_keys').getSingle();
    expect(row.read<int>('foreign_keys'), 1);
    await expectLater(
      db
          .into(db.ingestions)
          .insert(
            IngestionsCompanion.insert(
              id: UuidV7().next(),
              experienceId: UuidV7().next(),
              substanceRef: 'Caffeine',
              route: 'oral',
              units: 'mg',
              startAt: 0,
              tz: 'Europe/Madrid',
            ),
          ),
      throwsA(anything),
    );
    expect(await db.select(db.ingestions).get(), isEmpty);
  });

  group('schema creation is atomic and resumable', () {
    /// The schema objects of the encrypted file at [path], by name.
    Map<String, String?> schemaOf(String path, DatabaseKey key) {
      final raw = openEncryptedSqlite(path, key);
      try {
        return {
          for (final row in raw.select(
            'SELECT name, sql FROM sqlite_master '
            "WHERE name NOT LIKE 'sqlite_%'",
          ))
            row['name'] as String: row['sql'] as String?,
        };
      } finally {
        raw.close();
      }
    }

    int userVersion(String path, DatabaseKey key) {
      final raw = openEncryptedSqlite(path, key);
      try {
        return raw.select('PRAGMA user_version').single.values.single! as int;
      } finally {
        raw.close();
      }
    }

    /// The schema a fresh database gets, from a file of its own.
    Future<Map<String, String?>> freshSchema(DatabaseKey key) async {
      final fresh = File('${dir.path}/fresh.db');
      final db = await openAppDatabase(
        file: fresh,
        keys: managerWith(key),
        inBackground: false,
      );
      await db.close();
      return schemaOf(fresh.path, key);
    }

    for (final inBackground in [true, false]) {
      final where = inBackground ? 'in the background' : 'on this isolate';

      test('completes a schema a crash left half built at version 0, '
          '$where', () async {
        final key = DatabaseKey.generate();
        final fresh = await freshSchema(key);
        // Two tables and one index, as a crash in the middle of creating the
        // schema before this fix could leave them.
        openEncryptedSqlite(file.path, key)
          ..execute(fresh['experience']!)
          ..execute(fresh['setting']!)
          ..execute(fresh['experience_sort_at']!)
          ..close();
        expect(userVersion(file.path, key), 0);

        final db = await openAppDatabase(
          file: file,
          keys: managerWith(key),
          inBackground: inBackground,
        );
        await db.close();

        expect(schemaOf(file.path, key), fresh);
        expect(userVersion(file.path, key), AppDatabase.currentSchemaVersion);
      });

      test('a creation that fails part way leaves nothing behind, '
          '$where', () async {
        final key = DatabaseKey.generate();
        // A table squatting on an index name makes CREATE INDEX fail after
        // every table was created.
        openEncryptedSqlite(file.path, key)
          ..execute('CREATE TABLE experience_sort_at (x INTEGER)')
          ..close();

        await expectLater(
          openAppDatabase(
            file: file,
            keys: managerWith(key),
            inBackground: inBackground,
          ),
          throwsA(anything),
        );

        expect(schemaOf(file.path, key).keys, ['experience_sort_at']);
        expect(userVersion(file.path, key), 0);
      });
    }
  });
}
