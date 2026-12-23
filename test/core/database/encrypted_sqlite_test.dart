// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:zadrya/core/database/database_exception.dart';
import 'package:zadrya/core/database/encrypted_sqlite.dart';
import 'package:zadrya/core/security/database_key.dart';

/// The 16 bytes every unencrypted SQLite file starts with.
final List<int> _plainHeader = ascii.encode('SQLite format 3\x00');

void main() {
  late Directory dir;
  late String path;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('zadrya_sqlite_');
    path = '${dir.path}/zadrya.db';
  });

  tearDown(() => dir.deleteSync(recursive: true));

  void createWithRow(DatabaseKey key) {
    openEncryptedSqlite(path, key)
      ..execute('CREATE TABLE t (x INTEGER)')
      ..execute('INSERT INTO t VALUES (42)')
      ..close();
  }

  test('the tests run on SQLite3MultipleCiphers, not plain SQLite', () {
    // The sqlite3 build hook (pubspec.yaml, hooks) provides the host library.
    final db = sqlite3.openInMemory();
    addTearDown(db.close);
    final version = db.select('SELECT sqlite3mc_version() AS v').single['v'];
    expect(version, startsWith('SQLite3 Multiple Ciphers'));
  });

  test('the file on disk does not start with the SQLite header', () {
    createWithRow(DatabaseKey.generate());
    final bytes = File(path).readAsBytesSync();
    expect(bytes.length, greaterThan(_plainHeader.length));
    expect(bytes.sublist(0, _plainHeader.length), isNot(_plainHeader));
    expect(latin1.decode(bytes), isNot(contains('CREATE TABLE')));
  });

  test('reopens with the same key', () {
    final key = DatabaseKey.generate();
    createWithRow(key);
    final db = openEncryptedSqlite(path, DatabaseKey.fromHex(key.toHex()));
    addTearDown(db.close);
    expect(db.select('SELECT x FROM t').single['x'], 42);
  });

  test('uses AES-256 (SQLCipher 4 scheme) with foreign keys and secure '
      'delete on', () {
    final db = openEncryptedSqlite(path, DatabaseKey.generate());
    addTearDown(db.close);
    expect(db.select('PRAGMA cipher').single.values.single, 'sqlcipher');
    expect(db.select('PRAGMA legacy').single.values.single, '4');
    expect(db.select('PRAGMA foreign_keys').single.values.single, 1);
    expect(db.select('PRAGMA secure_delete').single.values.single, 1);
  });

  test('another SQLCipher version is refused', () {
    expect(
      () => openEncryptedSqlite(
        path,
        DatabaseKey.generate(),
        open: (uri) =>
            sqlite3.open(uri.replaceFirst('legacy=4', 'legacy=3'), uri: true),
      ),
      throwsA(
        isA<DatabaseEngineException>().having(
          (e) => e.message,
          'message',
          'PRAGMA legacy is 3, expected 4',
        ),
      ),
    );
  });

  test('a wrong key fails with a typed error and leaves the file intact', () {
    final key = DatabaseKey.generate();
    createWithRow(key);
    final before = File(path).readAsBytesSync();
    expect(
      () => openEncryptedSqlite(path, DatabaseKey.generate()),
      throwsA(isA<DatabaseKeyRejectedException>()),
    );
    expect(File(path).readAsBytesSync(), before);
    // And the right key still opens it.
    openEncryptedSqlite(path, key).close();
  });

  test('a file written by an earlier build still opens', () {
    final fixture = jsonDecode(
      File('test/fixtures/database/encrypted_file.json').readAsStringSync(),
    ) as Map<String, Object?>;
    File(path).writeAsBytesSync(base64Decode(fixture['base64']! as String));

    final key = DatabaseKey.fromHex(fixture['key']! as String);
    final db = openEncryptedSqlite(path, key);
    addTearDown(db.close);
    expect(db.select('SELECT x FROM t').single['x'], 42);
  });

  test('a library without the cipher is an engine error, and never blames the '
      'key', () {
    final key = DatabaseKey.generate();
    createWithRow(key);
    expect(
      () => openEncryptedSqlite(
        path,
        key,
        open: (uri) => _PlainDatabase(sqlite3.open(uri, uri: true)),
      ),
      throwsA(
        isA<DatabaseEngineException>().having(
          (e) => e.message,
          'message',
          'PRAGMA cipher is unsupported, expected sqlcipher',
        ),
      ),
    );
  });

  test('without a key the file cannot be read', () {
    createWithRow(DatabaseKey.generate());
    final db = sqlite3.open(path);
    addTearDown(db.close);
    expect(
      () => db.select('SELECT count(*) FROM sqlite_master'),
      throwsA(isA<SqliteException>().having((e) => e.resultCode, 'code', 26)),
    );
  });

  test('an unencrypted database is rejected, never adopted', () {
    sqlite3.open(path)
      ..execute('CREATE TABLE t (x INTEGER)')
      ..close();
    final before = File(path).readAsBytesSync();
    expect(before.sublist(0, _plainHeader.length), _plainHeader);
    expect(
      () => openEncryptedSqlite(path, DatabaseKey.generate()),
      throwsA(isA<DatabaseKeyRejectedException>()),
    );
    expect(File(path).readAsBytesSync(), before);
  });

  test('a file cut short is damaged, and is left as it is', () {
    final key = DatabaseKey.generate();
    createWithRow(key);
    final file = File(path);
    final cut = file.readAsBytesSync().sublist(0, 4096);
    file.writeAsBytesSync(cut);

    expect(
      () => openEncryptedSqlite(path, key),
      throwsA(
        isA<DatabaseDamagedException>().having((e) => e.cause, 'cause', isNull),
      ),
    );
    expect(file.readAsBytesSync(), cut);
  });

  test('an error of the system on reading the file says nothing about '
      'it', () {
    final key = DatabaseKey.generate();
    createWithRow(key);
    // SQLITE_BUSY, SQLITE_IOERR_READ, SQLITE_FULL, SQLITE_CANTOPEN,
    // SQLITE_NOMEM and SQLITE_IOERR_AUTH.
    for (final code in [5, 266, 13, 14, 7, 7178]) {
      expect(
        () => openEncryptedSqlite(
          path,
          key,
          open: (uri) =>
              _FailingReadDatabase(sqlite3.open(uri, uri: true), code),
        ),
        throwsA(isA<DatabaseEngineException>()),
        reason: 'code $code',
      );
    }
  });

  test('only two result codes say that the file cannot be read', () {
    for (final (code, unreadable) in [
      (26, true),
      (11, true),
      (267, true), // SQLITE_CORRUPT_VTAB, an extended code of 11
      (1, false),
      (5, false),
      (7, false),
      (8, false),
      (10, false),
      (13, false),
      (14, false),
      (19, false),
    ]) {
      final error = SqliteException(extendedResultCode: code, message: 'x');
      expect(saysDatabaseUnreadable(error), unreadable, reason: '$code');
    }
    expect(
      saysDatabaseUnreadable(
        const FormatException('database disk image is malformed'),
      ),
      isFalse,
      reason: 'never the text',
    );
  });

  test('without create a missing file is not created', () {
    expect(
      () => openEncryptedSqlite(path, DatabaseKey.generate(), create: false),
      throwsA(isA<DatabaseEngineException>()),
    );
    expect(File(path).existsSync(), isFalse);
  });

  test('a path that cannot be opened is an engine error', () {
    expect(
      () => openEncryptedSqlite(
        '${dir.path}/missing/dir/zadrya.db',
        DatabaseKey.generate(),
      ),
      throwsA(isA<DatabaseEngineException>()),
    );
  });

  test('a failing key statement never passes the key on', () {
    final key = DatabaseKey.generate();
    late _FailingKeyDatabase opened;
    try {
      openEncryptedSqlite(
        path,
        key,
        open: (uri) =>
            opened = _FailingKeyDatabase(sqlite3.open(uri, uri: true)),
      );
      fail('the failing key statement should have been reported');
    } on DatabaseEngineException catch (error) {
      expect(error.message, 'the key could not be set');
      expect(error.cause, isNull);
      expect(error.message, isNot(contains(key.toHex())));
      expect(error.toString(), isNot(contains(key.toHex())));
      expect(error.toString(), isNot(contains('PRAGMA key')));
    }
    expect(
      opened.failedStatement,
      contains(key.toHex()),
      reason: 'the injected failure carried the key, as SQLite would',
    );
    expect(opened.closed, isTrue);
  });

  test('errors never contain key material', () {
    final key = DatabaseKey.generate();
    createWithRow(DatabaseKey.generate());
    try {
      openEncryptedSqlite(path, key);
      fail('the wrong key should have been rejected');
    } on DatabaseOpenException catch (error) {
      expect(error.toString(), isNot(contains(key.toHex())));
      expect(error.toString(), startsWith('DatabaseKeyRejectedException: '));
    }
  });

  test('every open exception has a readable description', () {
    expect(
      const DatabaseDamagedException('cut short').toString(),
      'DatabaseDamagedException: cut short',
    );
    expect(
      const DatabaseEngineException('setup', 'cause').toString(),
      'DatabaseEngineException: setup (cause)',
    );
    expect(
      DatabaseTooNewException(3, 1).toString(),
      'DatabaseTooNewException: the database is at schema version 3, '
      'this app supports up to 1',
    );
  });
}

/// A connection whose read of the schema fails with [_code].
final class _FailingReadDatabase implements Database {
  new(this._inner, this._code);

  final Database _inner;
  final int _code;

  @override
  void execute(String sql, [List<Object?> parameters = const []]) =>
      _inner.execute(sql, parameters);

  @override
  ResultSet select(String sql, [List<Object?> parameters = const []]) =>
      sql.contains('sqlite_master')
      ? throw SqliteException(extendedResultCode: _code, message: 'injected')
      : _inner.select(sql, parameters);

  @override
  void close() => _inner.close();

  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// A plain SQLite library over an encrypted file: it answers the pragmas it
/// does not know with no rows, and cannot read the file.
final class _PlainDatabase implements Database {
  new(this._inner);

  final Database _inner;

  @override
  void execute(String sql, [List<Object?> parameters = const []]) {}

  @override
  ResultSet select(String sql, [List<Object?> parameters = const []]) =>
      sql.startsWith('PRAGMA')
      ? ResultSet(const [], null, const [])
      : throw SqliteException(
          extendedResultCode: 26,
          message: 'file is not a database',
        );

  @override
  void close() => _inner.close();

  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// A connection whose `PRAGMA key` fails with an error that carries the
/// statement, as a real SqliteException does.
final class _FailingKeyDatabase implements Database {
  new(this._inner);

  final Database _inner;
  String? failedStatement;
  bool closed = false;

  @override
  void execute(String sql, [List<Object?> parameters = const []]) {
    if (sql.startsWith('PRAGMA key')) {
      failedStatement = sql;
      throw SqliteException(
        extendedResultCode: 1,
        message: 'injected failure',
        causingStatement: sql,
      );
    }
    _inner.execute(sql, parameters);
  }

  @override
  void close() {
    closed = true;
    _inner.close();
  }

  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
