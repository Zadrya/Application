// SPDX-License-Identifier: GPL-3.0-or-later

/// What the journal repositories share: one transaction per write, typed
/// failures, and the checks of the rows a write refers to
/// (docs/adr/0026-journal-data-layer.md, "Writes").
library;

import 'dart:async';

import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/core/database/uuid_v7.dart';
import 'package:zadrya/features/journal/data/journal_exception.dart';
import 'package:zadrya/features/journal/data/journal_read.dart';

/// Runs [action] in one transaction of [database]: it lands completely or
/// not at all. A [JournalException] passes through; any other exception
/// becomes a [JournalStorageException] that keeps only its type. Errors
/// (an [ArgumentError] of a value type, for example) pass through too, after
/// the rollback.
Future<T> journalWrite<T>(
  AppDatabase database,
  Future<T> Function() action,
) async {
  try {
    return await database.write(action);
  } on JournalException {
    rethrow;
  } on Exception catch (error) {
    throw JournalStorageException('${error.runtimeType}');
  }
}

/// [stream] with every exception turned into a [JournalStorageException]
/// that keeps only its type, as [journalWrite] does.
Stream<T> journalStream<T>(Stream<T> stream) => stream.transform(
  StreamTransformer.fromHandlers(
    handleError: (error, stackTrace, sink) {
      sink.addError(
        error is JournalException || error is! Exception
            ? error
            : JournalStorageException('${error.runtimeType}'),
        stackTrace,
      );
    },
  ),
);

/// Throws [RecordNotFound] unless the experience [id] is stored.
Future<void> requireExperience(AppDatabase database, String id) async {
  final row =
      await (database.selectOnly(database.experiences)
            ..addColumns([database.experiences.id])
            ..where(database.experiences.id.equals(id)))
          .getSingleOrNull();
  if (row == null) throw RecordNotFound(JournalTable.experience, id);
}

/// Throws [RecordNotFound] when [substanceRef] is a custom substance id (a
/// UUIDv7) that is not stored. A canonical dataset name passes: the catalog
/// is the picker's.
Future<void> requireSubstance(AppDatabase database, String substanceRef) async {
  if (!UuidV7.pattern.hasMatch(substanceRef)) return;
  final row =
      await (database.selectOnly(database.customSubstances)
            ..addColumns([database.customSubstances.id])
            ..where(database.customSubstances.id.equals(substanceRef)))
          .getSingleOrNull();
  if (row == null) {
    throw RecordNotFound(JournalTable.customSubstance, substanceRef);
  }
}

/// Throws [RecordNotFound] when the custom unit [id] is given and not
/// stored, and [CustomUnitOfAnotherSubstance] when it is a unit of another
/// substance than [substanceRef].
Future<void> requireCustomUnit(
  AppDatabase database,
  String? id, {
  required String substanceRef,
}) async {
  if (id == null) return;
  final unitSubstance = database.customUnits.substanceRef;
  final row =
      await (database.selectOnly(database.customUnits)
            ..addColumns([unitSubstance])
            ..where(database.customUnits.id.equals(id)))
          .getSingleOrNull();
  if (row == null) throw RecordNotFound(JournalTable.customUnit, id);
  if (row.read(unitSubstance) != substanceRef) {
    throw CustomUnitOfAnotherSubstance(id);
  }
}
