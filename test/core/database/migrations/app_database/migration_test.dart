// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:drift/drift.dart';
import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/core/database/app_database.dart';

import 'generated/schema.dart';

/// Checks the database the app creates against the schema dumps in
/// drift_schemas/app_database/ (`make database-schema`). Every new schema
/// version adds a dump, a step in app_database.steps.dart and a case here
/// that migrates from each older version with data.
void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late SchemaVerifier verifier;

  setUpAll(() {
    // As in the app (encrypted_sqlite.dart): AppDatabase refuses to open
    // with foreign keys off.
    verifier = SchemaVerifier(
      GeneratedHelper(),
      setup: (raw) => raw.execute('PRAGMA foreign_keys = ON'),
    );
  });

  test('every dumped version is known to the generated helper', () {
    expect(GeneratedHelper.versions.last, AppDatabase.currentSchemaVersion);
  });

  test('a v1 database created from scratch matches the v1 dump', () async {
    final schema = await verifier.schemaAt(1);
    final db = AppDatabase(schema.newConnection());
    addTearDown(db.close);
    await verifier.migrateAndValidate(db, 1);
  });

  for (final from in GeneratedHelper.versions) {
    for (final to in GeneratedHelper.versions.where((v) => v > from)) {
      test('migrates from v$from to v$to', () async {
        final schema = await verifier.schemaAt(from);
        final db = AppDatabase(schema.newConnection());
        addTearDown(db.close);
        await verifier.migrateAndValidate(db, to);
      });
    }
  }
}
