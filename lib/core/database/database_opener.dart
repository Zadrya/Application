// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/isolate.dart' show DriftIsolate;
import 'package:drift/native.dart';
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
/// - a wrong key throws `DatabaseKeyRejectedException`, a library without
///   encryption `DatabaseEngineException`, and a file from a newer app
///   `DatabaseTooNewException`.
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
