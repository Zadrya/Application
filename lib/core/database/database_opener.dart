// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';
import 'dart:isolate';

import 'package:drift/drift.dart';
import 'package:drift/isolate.dart' show DriftIsolate;
import 'package:drift/native.dart';
import 'package:sqlite3/sqlite3.dart' show Database, SqliteException;
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/core/database/database_exception.dart';
import 'package:zadrya/core/database/encrypted_sqlite.dart';
import 'package:zadrya/core/security/database_key.dart';
import 'package:zadrya/core/security/database_key_manager.dart';

/// Opens the encrypted database in [file] with the stored key, creating and
/// migrating it as needed (docs/SPEC.md, "Local data model").
///
/// Fails closed:
/// - with no stored key it throws `DatabaseKeyMissingException` before the
///   file is touched;
/// - a wrong key throws `DatabaseKeyRejectedException`, a file cut short or
///   damaged where opening reads it `DatabaseDamagedException`, a library
///   without encryption `DatabaseEngineException`, and a file from a newer
///   app `DatabaseTooNewException`.
///
/// The connection runs on a background isolate unless [inBackground] is false
/// (tests that need the same isolate).
Future<AppDatabase> openAppDatabase({
  required File file,
  required DatabaseKeyManager keys,
  bool inBackground = true,
}) async {
  final key = await keys.readKey();
  final path = file.absolute.path;

  // Checked here first, on this isolate, so errors keep their types: across
  // the isolate boundary they would arrive as DriftRemoteException. The
  // background isolate repeats the same steps on its own connection.
  final check = openEncryptedSqlite(path, key);
  try {
    final version = check.select('PRAGMA user_version').single.values.single;
    if (version is int && version > AppDatabase.currentSchemaVersion) {
      throw DatabaseTooNewException(version, AppDatabase.currentSchemaVersion);
    }
  } finally {
    check.close();
  }

  final QueryExecutor executor;
  if (inBackground) {
    final isolate = await DriftIsolate.spawn(_opener(path, key.toHex()));
    executor = await isolate.connect(singleClientMode: true);
  } else {
    executor = NativeDatabase.opened(openEncryptedSqlite(path, key));
  }

  final database = AppDatabase(executor);
  try {
    // Opening runs the migrations; do it now so failures surface here.
    await database.customSelect('SELECT 1').get();
  } on Object {
    await database.close();
    rethrow;
  }
  return database;
}

/// Built outside [openAppDatabase] so the closure sent to the isolate
/// captures only the path and the key.
QueryExecutor Function() _opener(String path, String keyHex) =>
    () => NativeDatabase.opened(
      openEncryptedSqlite(path, DatabaseKey.fromHex(keyHex)),
    );

/// Whether the database in [file] certainly cannot be read with the stored
/// key: SQLite rejects the key or reports damage when the file is opened or
/// when one of [reads] runs, the statements the caller could not do without.
/// The last check before a journal is erased because it cannot be opened
/// (docs/adr/0061-unreadable-database.md), so anything else is false: a file
/// that can be read, damage that [reads] do not meet, no file, a file that
/// cannot be opened now, or any other error. Creates no file.
///
/// Only an error SQLite throws counts. Its own checks (`PRAGMA quick_check`)
/// report a read that the system refused as a row of text, like damage.
///
/// Runs on a background isolate unless [inBackground] is false. Throws a
/// `KeyStoreException` when the key cannot be read.
Future<bool> isDatabaseUnreadable({
  required File file,
  required DatabaseKeyManager keys,
  required List<String> reads,
  bool inBackground = true,
}) async {
  final key = await keys.readKey();
  final check = _unreadableCheck(file.absolute.path, key.toHex(), reads);
  return inBackground ? await Isolate.run(check) : check();
}

/// Built outside [isDatabaseUnreadable], as [_opener] is.
bool Function() _unreadableCheck(
  String path,
  String keyHex,
  List<String> reads,
) => () {
  final Database db;
  try {
    db = openEncryptedSqlite(path, DatabaseKey.fromHex(keyHex), create: false);
  } on DatabaseOpenException catch (error) {
    return error is DatabaseKeyRejectedException ||
        error is DatabaseDamagedException;
  }
  try {
    reads.forEach(db.select);
    return false;
  } on SqliteException catch (error) {
    return saysDatabaseUnreadable(error);
  } finally {
    db.close();
  }
};
