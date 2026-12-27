// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/features/journal/data/journal_exception.dart';
import 'package:zadrya/features/journal/data/journal_read.dart';
import 'package:zadrya/features/journal/data/journal_store.dart';

import 'journal_test_support.dart';

void main() {
  late AppDatabase db;

  setUp(() => db = openTestDatabase());
  tearDown(() => db.close());

  group('journalWrite', () {
    test('a failure part way writes nothing', () async {
      await expectLater(
        journalWrite(db, () async {
          await insertRawExperience(db, '019ad2a0-0000-7000-8000-0000000000e1');
          throw const IngestionMoved('x');
        }),
        throwsA(isA<IngestionMoved>()),
      );
      expect(await countRows(db, 'experience'), 0);
    });

    test('a database error keeps only its type', () async {
      await expectLater(
        journalWrite(
          db,
          () =>
              db.customStatement("INSERT INTO experience (id) VALUES ('Ana')"),
        ),
        throwsA(
          isA<JournalStorageException>()
              .having((e) => e.errorType, 'errorType', 'SqliteException')
              .having((e) => '$e', 'text', isNot(contains('Ana'))),
        ),
      );
    });

    test('an error of a value type passes through', () async {
      await expectLater(
        journalWrite<void>(db, () async => throw ArgumentError('dose')),
        throwsArgumentError,
      );
    });
  });

  group('journalStream', () {
    test('turns exceptions into typed failures, keeps the rest', () async {
      expect(
        journalStream(db, Stream<int>.error(const FormatException('Ana'))),
        emitsError(
          isA<JournalStorageException>().having(
            (e) => e.errorType,
            'errorType',
            'FormatException',
          ),
        ),
      );
      expect(
        journalStream(db, Stream<int>.error(const CustomUnitInUse('u'))),
        emitsError(isA<CustomUnitInUse>()),
      );
      expect(
        journalStream(db, Stream<int>.error(StateError('closed'))),
        emitsError(isA<StateError>()),
      );
      expect(journalStream(db, Stream.value(1)), emits(1));
    });
  });

  test('failures name rows by identifier only', () {
    expect(
      const RecordNotFound(JournalTable.timedNote, 'n').toString(),
      'RecordNotFound(timedNote, n)',
    );
    expect(const IngestionMoved('i').toString(), 'IngestionMoved(i)');
    expect(
      const FutureIngestionNotPlanned().toString(),
      'FutureIngestionNotPlanned()',
    );
    expect(const CustomUnitInUse('u').toString(), 'CustomUnitInUse(u)');
    expect(
      const CustomSubstanceUnitChanged('s').toString(),
      'CustomSubstanceUnitChanged(s)',
    );
    expect(
      const CustomSubstanceInUse('s').toString(),
      'CustomSubstanceInUse(s)',
    );
    expect(
      const JournalStorageException('SqliteException').toString(),
      'JournalStorageException(SqliteException)',
    );
  });
}
