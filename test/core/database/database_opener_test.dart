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

  group('isDatabaseUnreadable', () {
    const reads = ['SELECT * FROM dataset_state', 'SELECT * FROM setting'];
    late DatabaseKey key;

    setUp(() async {
      key = DatabaseKey.generate();
      final db = await openAppDatabase(file: file, keys: managerWith(key));
      await db.close();
    });

    /// The first page, from 1, of the b-tree of [table].
    int pageOf(String table) {
      final raw = openEncryptedSqlite(file.path, key);
      try {
        final rows = raw.select(
          'SELECT rootpage FROM sqlite_master WHERE name = ?',
          [table],
        );
        return rows.single['rootpage'] as int;
      } finally {
        raw.close();
      }
    }

    /// Writes over some bytes in the middle of a page, counted from 1.
    void damagePage(int page) => file.openSync(mode: FileMode.append)
      ..setPositionSync((page - 1) * 4096 + 100)
      ..writeFromSync(List.filled(16, 0x55))
      ..closeSync();

    for (final inBackground in [true, false]) {
      final where = inBackground ? 'in the background' : 'on this isolate';

      Future<bool> check([DatabaseKey? other]) => isDatabaseUnreadable(
        file: file,
        keys: managerWith(other ?? key),
        reads: reads,
        inBackground: inBackground,
      );

      test('is true for another key and for damage that stops the start, and '
          'changes nothing, $where', () async {
        final healthy = file.readAsBytesSync();
        final setting = pageOf('setting');
        expect(await check(DatabaseKey.generate()), isTrue);
        for (final (name, damage) in <(String, void Function())>[
          ('the first page', () => damagePage(1)),
          ('a page of a table that is read', () => damagePage(setting)),
          (
            'cut to a few bytes',
            () => file.writeAsBytesSync(healthy.sublist(0, 100)),
          ),
          (
            'cut in the middle',
            () => file.writeAsBytesSync(healthy.sublist(0, 10 * 4096 + 7)),
          ),
          (
            'zeros',
            () => file.writeAsBytesSync(List.filled(healthy.length, 0)),
          ),
        ]) {
          file.writeAsBytesSync(healthy);
          damage();
          final damaged = file.readAsBytesSync();
          expect(await check(), isTrue, reason: name);
          expect(file.readAsBytesSync(), damaged, reason: name);
        }
      });

      test('is false for a healthy file, one from a newer app, no file and '
          'a path that is not a file, $where', () async {
        expect(await check(), isFalse);
        openEncryptedSqlite(file.path, key)
          ..execute('PRAGMA user_version = 99')
          ..close();
        expect(await check(), isFalse);

        file.deleteSync();
        expect(await check(), isFalse);
        expect(file.existsSync(), isFalse);

        Directory(file.path).createSync();
        expect(await check(), isFalse);
      });
    }

    test('is false when SQLite reports damage but the file cannot be read '
        'whole, or not twice in a row', () async {
      final healthy = file.readAsBytesSync();
      Future<bool> check(bool Function(String path) readWhole) =>
          isDatabaseUnreadable(
            file: file,
            keys: managerWith(key),
            reads: reads,
            inBackground: false,
            readWhole: readWhole,
          );
      damagePage(1);
      expect(await check(readWholeFile), isTrue);
      expect(await check((_) => false), isFalse);
      expect(
        await check((_) {
          file.writeAsBytesSync(healthy);
          return true;
        }),
        isFalse,
      );
    });

    test('reads every file SQLite keeps next to it, and is false when one '
        'cannot be read, appears, goes or changes', () async {
      damagePage(1);
      final damaged = file.readAsBytesSync();
      // Not a hot journal: SQLite leaves files it does not understand alone.
      for (final suffix in ['-journal', '-wal', '-shm']) {
        final side = File('${file.path}$suffix');
        Future<bool> check(bool Function(String path) readWhole) {
          file.writeAsBytesSync(damaged);
          return isDatabaseUnreadable(
            file: file,
            keys: managerWith(key),
            reads: reads,
            inBackground: false,
            readWhole: readWhole,
          );
        }

        void leave() => side.writeAsBytesSync(List.filled(700, 0));

        leave();
        final read = <String>[];
        await check((path) {
          read.add(path);
          return readWholeFile(path);
        });
        expect(read, contains(side.path), reason: suffix);

        for (final (name, setUp, change)
            in <(String, void Function(), void Function())>[
              ('appears', () {}, leave),
              (
                'goes',
                leave,
                // SQLite may have removed it before.
                () => side.existsSync() ? side.deleteSync() : null,
              ),
              (
                'grows',
                leave,
                () => side.writeAsBytesSync([0], mode: FileMode.append),
              ),
            ]) {
          if (side.existsSync()) side.deleteSync();
          setUp();
          var changed = false;
          expect(
            await check((_) {
              if (!changed) change();
              return changed = true;
            }),
            isFalse,
            reason: '$suffix $name',
          );
        }
        leave();
        expect(await check((path) => path != side.path), isFalse);
        if (side.existsSync()) side.deleteSync();
      }
      expect(
        await isDatabaseUnreadable(
          file: file,
          keys: managerWith(key),
          reads: reads,
        ),
        isTrue,
      );
    });

    test('the whole file is read, whatever its length, and nothing else '
        'counts as read', () {
      for (final length in [0, 1, 64 * 1024, 64 * 1024 + 1, 200000]) {
        file.writeAsBytesSync(List.filled(length, 7));
        expect(readWholeFile(file.path), isTrue, reason: '$length');
      }
      expect(readWholeFile(dir.path), isFalse);
      file.deleteSync();
      expect(readWholeFile(file.path), isFalse);
      if (Platform.isLinux) {
        // A file whose read the kernel refuses with EIO.
        expect(readWholeFile('/proc/self/mem'), isFalse);
      }
    });

    test('is false for damage in a page the start does not read', () async {
      damagePage(pageOf('experience'));
      expect(
        await isDatabaseUnreadable(
          file: file,
          keys: managerWith(key),
          reads: reads,
        ),
        isFalse,
      );
      final db = await openAppDatabase(file: file, keys: managerWith(key));
      await db.close();
    });

    test('is false for a row that breaks a CHECK constraint', () async {
      openEncryptedSqlite(file.path, key)
        ..execute('PRAGMA ignore_check_constraints = ON')
        ..execute(
          'INSERT INTO dataset_state (id, active_version, schema_version, '
          'source, sha256, installed_at) '
          "VALUES (2, '1', '1', 'nowhere', 'x', 0)",
        )
        ..close();
      expect(
        await isDatabaseUnreadable(
          file: file,
          keys: managerWith(key),
          reads: reads,
        ),
        isFalse,
      );
    });

    for (final (name, version, failure) in [
      ('a newer app', 99, isA<DatabaseTooNewException>()),
      ('this version', 1, isA<DatabaseEngineException>()),
    ]) {
      test('a schema of $name that SQLite cannot parse is not '
          'damage', () async {
        openEncryptedSqlite(file.path, key)
          ..execute('PRAGMA writable_schema = ON')
          ..execute(
            "UPDATE sqlite_master SET sql = sql || ' FUTURE OPTION' "
            "WHERE name = 'experience'",
          )
          ..execute('PRAGMA user_version = $version')
          ..close();
        final before = file.readAsBytesSync();

        await expectLater(
          openAppDatabase(file: file, keys: managerWith(key)),
          throwsA(failure),
        );
        expect(
          await isDatabaseUnreadable(
            file: file,
            keys: managerWith(key),
            reads: reads,
          ),
          isFalse,
        );
        expect(file.readAsBytesSync(), before);
      });
    }

    test('fails when the key cannot be read', () async {
      await expectLater(
        isDatabaseUnreadable(file: file, keys: managerWith(null), reads: reads),
        throwsA(isA<DatabaseKeyMissingException>()),
      );
      await expectLater(
        isDatabaseUnreadable(
          file: file,
          keys: DatabaseKeyManager(
            FakeKeyStore(fault: FakeKeyStoreFault.failRead),
          ),
          reads: reads,
        ),
        throwsA(isA<KeyStoreReadException>()),
      );
    });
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
