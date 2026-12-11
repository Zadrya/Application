// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:zadrya/core/database/app_database.dart';

/// A fresh in-memory database over SQLite3MultipleCiphers, with foreign keys
/// on as `openAppDatabase` sets them (test/core/database/app_database_test.dart).
AppDatabase openTestDatabase() => AppDatabase(
  NativeDatabase.memory(
    setup: (raw) => raw.execute('PRAGMA foreign_keys = ON'),
  ),
);

/// The number of rows of [table].
Future<int> countRows(AppDatabase db, String table) async {
  final row = await db
      .customSelect('SELECT count(*) AS n FROM $table')
      .getSingle();
  return row.read<int>('n');
}

/// Inserts an experience row as an import could, bypassing the repositories.
Future<void> insertRawExperience(
  AppDatabase db,
  String id, {
  int createdAt = 0,
  int sortAt = 0,
}) => db
    .into(db.experiences)
    .insert(
      ExperiencesCompanion.insert(id: id, createdAt: createdAt, sortAt: sortAt),
    );

/// Inserts an ingestion row as an import could, bypassing the repositories.
Future<void> insertRawIngestion(
  AppDatabase db, {
  required String id,
  required String experienceId,
  String substanceRef = 'Caffeine',
  String route = 'oral',
  int startAt = 0,
  String tz = 'Europe/Madrid',
  String? consumerName,
  bool isPlanned = false,
}) => db
    .into(db.ingestions)
    .insert(
      IngestionsCompanion.insert(
        id: id,
        experienceId: experienceId,
        substanceRef: substanceRef,
        route: route,
        units: 'mg',
        startAt: startAt,
        tz: tz,
        consumerName: Value(consumerName),
        isPlanned: Value(isPlanned),
      ),
    );
