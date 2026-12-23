// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:drift/isolate.dart' show DriftRemoteException;
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:sqlite3/sqlite3.dart';
import 'package:zadrya/core/database/database_exception.dart';
import 'package:zadrya/core/security/database_key.dart';

/// The SQLite3MultipleCiphers scheme: SQLCipher version 4, which is AES-256 in
/// CBC mode with an HMAC-SHA512 per page (docs/SPEC.md, "Non-functional
/// requirements": "AES-256 via SQLite3MultipleCiphers"). It is chosen in the
/// URI, so `PRAGMA key` is the first statement on the connection.
const cipherParameters = {'cipher': 'sqlcipher', 'legacy': '4'};

/// The SQLite result code for "file is not a database".
const _sqliteNotADatabase = 26;

/// The SQLite result code for "database disk image is malformed". Each page
/// has an HMAC, so a page that is not what was written gives it too.
const _sqliteCorrupt = 11;

/// Whether [error], thrown by a statement on the database, says that the file
/// itself cannot be read with its key: it is damaged, or not a database under
/// that key. Any other error, such as a full disk, a refused read or a busy
/// file, says nothing about the file
/// (docs/adr/0061-unreadable-database.md).
bool saysDatabaseUnreadable(Object error) {
  // From the database's own isolate.
  final cause = error is DriftRemoteException ? error.remoteCause : error;
  return cause is SqliteException &&
      (cause.resultCode == _sqliteNotADatabase ||
          cause.resultCode == _sqliteCorrupt);
}

/// Opens the encrypted database at [path] with [key], creating the file if
/// needed unless [create] is false, and returns the open connection.
///
/// In order: the cipher scheme comes from the URI; `PRAGMA key` with the raw
/// 256-bit key is the first statement; the connection must report the expected
/// cipher and legacy version (a plain SQLite library ignores `PRAGMA key`,
/// would write clear text and would blame the key for an encrypted file); a
/// read of the schema fails if the key is wrong; then foreign keys and secure
/// delete are turned on and checked.
///
/// Throws [DatabaseKeyRejectedException] when the key does not decrypt the
/// file, [DatabaseDamagedException] when SQLite reports it as damaged, and
/// [DatabaseEngineException] when the library cannot encrypt, a setting does
/// not hold or the file cannot be opened or read. The connection is closed on
/// any failure.
///
/// [open] opens the URI; tests replace it to inject failures.
Database openEncryptedSqlite(
  String path,
  DatabaseKey key, {
  bool create = true,
  @visibleForTesting Database Function(String uri) open = _openUri,
}) {
  final uri = Uri(
    scheme: 'file',
    path: File(path).absolute.path,
    queryParameters: {...cipherParameters, if (!create) 'mode': 'rw'},
  );
  final Database db;
  try {
    db = open(uri.toString());
  } on SqliteException catch (error) {
    throw DatabaseEngineException('the database file cannot be opened', error);
  }
  try {
    // The hexadecimal form is validated by DatabaseKey: 64 hex digits, so it
    // cannot break out of the literal. x'...' is a raw key: no key derivation.
    try {
      db.execute('PRAGMA key = "x\'${key.toHex()}\'"');
    } on SqliteException {
      // No cause: a SqliteException prints its statement, which holds the key.
      throw const DatabaseEngineException('the key could not be set');
    }
    // Before the file is read: these pragmas do not read it, and a library
    // without this cipher would call every healthy journal undecipherable.
    _require(db, 'PRAGMA cipher', cipherParameters['cipher']!);
    // SQLite3MultipleCiphers answers this pragma with text.
    _require(db, 'PRAGMA legacy', cipherParameters['legacy']!);
    try {
      db.select('SELECT count(*) FROM sqlite_master');
    } on SqliteException catch (error) {
      throw switch (error.resultCode) {
        _sqliteNotADatabase => const DatabaseKeyRejectedException(
          'the key does not decrypt the database file',
        ),
        _sqliteCorrupt => const DatabaseDamagedException(
          'the database file is damaged',
        ),
        _ => DatabaseEngineException('the database file cannot be read', error),
      };
    }
    db
      ..execute('PRAGMA foreign_keys = ON')
      ..execute('PRAGMA secure_delete = ON');
    _require(db, 'PRAGMA foreign_keys', 1);
    _require(db, 'PRAGMA secure_delete', 1);
    return db;
  } on DatabaseOpenException {
    db.close();
    rethrow;
  } on SqliteException catch (error) {
    db.close();
    throw DatabaseEngineException('the database could not be set up', error);
  }
}

void _require(Database db, String pragma, Object expected) {
  final rows = db.select(pragma);
  final actual = rows.isEmpty ? null : rows.first.values.first;
  if (actual != expected) {
    throw DatabaseEngineException(
      '$pragma is ${actual ?? 'unsupported'}, expected $expected',
    );
  }
}

Database _openUri(String uri) => sqlite3.open(uri, uri: true);
