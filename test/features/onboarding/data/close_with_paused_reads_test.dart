// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:drift/drift.dart' show TableUpdate;
import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/core/database/read_errors.dart';
import 'package:zadrya/core/time/clock.dart';
import 'package:zadrya/features/journal/data/ingestion_repository.dart';
import 'package:zadrya/features/settings/data/settings_repository.dart';

import '../real_ports.dart';

const limit = Timeout(Duration(seconds: 30));

/// Drift waits, when it closes, until every listener of a query has heard of
/// it, which one that is paused never does. Riverpod pauses the reads of every
/// screen under another one (docs/adr/0043-wiping-all-data.md, Amendment
/// 2026-12-24).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final inBackground in [true, false]) {
    group(inBackground ? 'on its isolate' : 'on this isolate', () {
      late RealPorts real;
      late AppDatabase db;
      late List<StreamSubscription<Object>> reads;
      late List<Object> events;
      late int ended;

      void listen({bool paused = false}) {
        for (final stream in <Stream<Object>>[
          SettingsRepository(db).watch(SettingKey.journalView),
          IngestionRepository(
            database: db,
            clock: FixedClock(DateTime.utc(2026, 12, 5)),
            groupingWindow: () async => const Duration(hours: 12),
          ).watchAll(),
        ]) {
          final read = stream.listen(
            events.add,
            onError: events.add,
            onDone: () => ended++,
          );
          if (paused) read.pause();
          reads.add(read);
        }
      }

      setUp(() async {
        real = RealPorts(inBackground: inBackground);
        await real.open();
        db = real.ports.database!;
        events = [];
        ended = 0;
        reads = [];
        listen();
      });
      tearDown(() async {
        for (final read in reads) {
          await read.cancel();
        }
        await real.dispose();
      });

      Future<void> firstRows() async {
        while (events.length < reads.length) {
          await Future<void>.delayed(const Duration(milliseconds: 1));
        }
      }

      for (final (name, before) in [
        ('paused after their first rows', firstRows),
        ('paused before their first rows', () async {}),
        (
          'paused after an error',
          () async {
            await firstRows();
            events.clear();
            await db.customStatement('DROP TABLE setting');
            await db.customStatement('DROP TABLE ingestion');
            db.notifyUpdates({
              TableUpdate.onTable(db.settings),
              TableUpdate.onTable(db.ingestions),
            });
            await firstRows();
          },
        ),
      ]) {
        test('closes with reads $name', timeout: limit, () async {
          await before();
          for (final read in reads) {
            read.pause();
          }
          // Until then a pause after an error does not reach the database.
          if (events.any((e) => e is Exception)) {
            await Future<void>.delayed(errorPause * 1.1);
          }
          events.clear();
          await real.ports.closeDatabase();
          await expectLater(
            db.customSelect('SELECT 1').get(),
            throwsA(anything),
          );

          for (final read in reads) {
            read.resume();
          }
          await pumpEventQueue();
          expect(ended, reads.length);
          expect(events, isEmpty);
        });
      }

      test(
        'closes with reads that start while it closes, or after it, '
        'paused or not',
        timeout: limit,
        () async {
          await firstRows();
          events.clear();
          final closed = real.ports.closeDatabase();
          // The same queries: Drift gives them the streams it has yet to end.
          listen(paused: true);
          listen();
          await closed;
          listen(paused: true);
          listen();

          for (final read in reads) {
            if (read.isPaused) read.resume();
          }
          await pumpEventQueue();
          expect(ended, reads.length);
          expect(events, isEmpty);
        },
      );

      test('closes with reads that are not paused', timeout: limit, () async {
        await firstRows();
        await real.ports.closeDatabase();
        await pumpEventQueue();
        expect(ended, reads.length);
      });
    });
  }
}
