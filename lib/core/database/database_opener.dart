// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';
import 'dart:isolate';

import 'package:drift/drift.dart';
import 'package:drift/isolate.dart' show DriftIsolate;
import 'package:drift/native.dart';
import 'package:flutter/foundation.dart' show mapEquals, visibleForTesting;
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
  _open(path, key).close();

  final QueryExecutor executor;
  if (inBackground) {
    final isolate = await DriftIsolate.spawn(_opener(path, key.toHex()));
    executor = await isolate.connect(singleClientMode: true);
  } else {
    executor = NativeDatabase.opened(_open(path, key));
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

Database _open(String path, DatabaseKey key, {bool create = true}) =>
    openEncryptedSqlite(
      path,
      key,
      create: create,
      supportedVersion: AppDatabase.currentSchemaVersion,
    );

/// Built outside [openAppDatabase] so the closure sent to the isolate
/// captures only the path and the key.
QueryExecutor Function() _opener(String path, String keyHex) =>
    () => NativeDatabase.opened(_open(path, DatabaseKey.fromHex(keyHex)));

/// Whether the database in [file] certainly cannot be read with the stored
/// key. Asked before the start says so, and again right before a journal is
/// erased because of it (docs/adr/0061-unreadable-database.md).
///
/// True only when three things happen in a row:
/// 1. SQLite rejects the key or reports damage when the file is opened or when
///    one of [reads] runs, the statements the caller could not do without;
/// 2. every byte of the file, and of each file SQLite keeps next to it, can be
///    read without SQLite ([readWhole], for one file);
/// 3. SQLite says the same when it tries again. Before the first step, after
///    the second and after the last the same files exist, with the same
///    lengths.
///
/// The second and the third are there because SQLite gives the code of a
/// damaged file for some reads that the system refused too (`EIO`), so that a
/// passing error of the storage looks like a damaged journal. That includes the
/// reads of the rollback journal a kill during a write leaves, which SQLite
/// has to undo first; undoing it changes the files, so an attempt that did is
/// never the proof, and the next one opens a healthy database.
///
/// Anything else is false: a file that can be read, one from a newer app,
/// damage that [reads] do not meet, no file, a file that cannot be opened now,
/// or any other error. Creates no file. Only an error SQLite throws counts: its
/// own checks (`PRAGMA quick_check`) report a refused read as a row of text.
///
/// Runs on a background isolate unless [inBackground] is false. Throws a
/// `KeyStoreException` when the key cannot be read.
Future<bool> isDatabaseUnreadable({
  required File file,
  required DatabaseKeyManager keys,
  required List<String> reads,
  bool inBackground = true,
  @visibleForTesting bool Function(String path) readWhole = readWholeFile,
}) async {
  final key = await keys.readKey();
  final path = file.absolute.path;
  final check = _unreadableCheck(path, key.toHex(), reads, readWhole);
  return inBackground ? await Isolate.run(check) : check();
}

/// Built outside [isDatabaseUnreadable], as [_opener] is.
bool Function() _unreadableCheck(
  String path,
  String keyHex,
  List<String> reads,
  bool Function(String path) readWhole,
) => () {
  final before = _databaseFiles(path);
  return before != null &&
      _sqliteCannotRead(path, keyHex, reads) &&
      before.keys.every(readWhole) &&
      mapEquals(before, _databaseFiles(path)) &&
      _sqliteCannotRead(path, keyHex, reads) &&
      mapEquals(before, _databaseFiles(path));
};

/// The files of the database at [path] that exist, with their lengths: itself
/// and what SQLite can keep next to it. Null when that cannot be told, or when
/// the database itself does not exist.
Map<String, int>? _databaseFiles(String path) {
  final lengths = <String, int>{};
  for (final suffix in const ['', '-journal', '-wal', '-shm']) {
    final file = File('$path$suffix');
    try {
      lengths[file.path] = file.lengthSync();
    } on PathNotFoundException {
      if (suffix.isEmpty) return null;
    } on FileSystemException {
      return null;
    }
  }
  return lengths;
}

bool _sqliteCannotRead(String path, String keyHex, List<String> reads) {
  final Database db;
  try {
    db = _open(path, DatabaseKey.fromHex(keyHex), create: false);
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
}

/// Whether every byte of the file at [path] can be read now: no read fails,
/// and there are as many bytes as the file is long, before and after. The
/// content, which is encrypted, goes through one buffer and nowhere else.
///
/// Closing the file drops the locks this process has on it (POSIX), so no
/// statement may be running on it.
@visibleForTesting
bool readWholeFile(String path) {
  final file = File(path);
  try {
    final length = file.lengthSync();
    final reader = file.openSync();
    var total = 0;
    try {
      final buffer = Uint8List(64 * 1024);
      for (var read = -1; read != 0; total += read) {
        read = reader.readIntoSync(buffer);
      }
    } finally {
      reader.closeSync();
    }
    return total == length && file.lengthSync() == length;
  } on FileSystemException {
    return false;
  }
}
