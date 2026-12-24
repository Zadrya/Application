// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:drift/drift.dart' show TableUpdate;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/core/database/read_errors.dart';
import 'package:zadrya/features/journal/application/calendar_providers.dart';
import 'package:zadrya/features/journal/application/journal_list_providers.dart';
import 'package:zadrya/features/onboarding/application/app_database_provider.dart';
import 'package:zadrya/features/settings/data/settings_repository.dart';
import 'package:zadrya/features/stats/application/stats_providers.dart';

import '../../features/journal/data/journal_test_support.dart';
import '../../features/surfaces/application/provider_updates.dart';

void main() {
  group('keepReadErrors', () {
    late int resumes;
    late StreamController<int> source;
    late List<Object> events;
    late StreamSubscription<int> subscription;

    /// Listens to a source as Drift gives it, and runs [body] in fake time.
    Future<void> run(WidgetTester tester, Future<void> Function() body) async {
      resumes = 0;
      events = [];
      source = StreamController<int>(onResume: () => resumes++);
      final db = openTestDatabase();
      subscription = keepReadErrors(
        db,
        source.stream,
      ).listen(events.add, onError: (Object e) => events.add('$e'));
      await body();
      unawaited(subscription.cancel());
      await tester.pump();
      expect(source.hasListener, isFalse);
      unawaited(db.close());
      await tester.pump();
    }

    testWidgets('a short pause after an error does not reach the source', (
      tester,
    ) async {
      await run(tester, () async {
        source.addError('unreadable');
        await tester.pump();
        subscription.pause();
        expect(source.isPaused, isFalse);
        await tester.pump(errorPause ~/ 2);
        subscription.resume();
        await tester.pump(errorPause * 2);
        expect(resumes, 0);
        expect(source.isPaused, isFalse);
        expect(events, ['unreadable']);
      });
    });

    testWidgets(
      'a long pause after an error reaches it, so that it is read again '
      'after',
      (tester) async {
        await run(tester, () async {
          source.addError('unreadable');
          await tester.pump();
          subscription.pause();
          await tester.pump(errorPause);
          expect(source.isPaused, isTrue);
          subscription.resume();
          await tester.pump();
          expect(resumes, 1);
        });
      },
    );

    testWidgets(
      'data read during a short pause is kept, and pauses the source',
      (tester) async {
        await run(tester, () async {
          source.addError('unreadable');
          await tester.pump();
          subscription.pause();
          source.add(1);
          await tester.pump();
          expect(source.isPaused, isTrue);
          expect(events, ['unreadable']);
          subscription.resume();
          await tester.pump();
          expect(events, ['unreadable', 1]);
        });
      },
    );

    // The framework fails this test when a timer is left.
    testWidgets('a pause that ends with the listener leaves no timer', (
      tester,
    ) async {
      await run(tester, () async {
        source.addError('unreadable');
        await tester.pump();
        subscription.pause();
      });
    });

    testWidgets(
      'without an error, or after new data, a pause reaches it at once',
      (tester) async {
        await run(tester, () async {
          subscription.pause();
          expect(source.isPaused, isTrue);
          subscription.resume();
          source
            ..addError('unreadable')
            ..add(1);
          await tester.pump();
          subscription.pause();
          expect(source.isPaused, isTrue);
          subscription.resume();
        });
      },
    );

    testWidgets('closing the database ends a pause after an error', (
      tester,
    ) async {
      final db = openTestDatabase();
      final source = StreamController<int>();
      // Never cancelled, which would end the pause too.
      // ignore: cancel_subscriptions
      final subscription = keepReadErrors(
        db,
        source.stream,
      ).listen(null, onError: (_) {});
      source.addError('unreadable');
      await tester.pump();
      subscription.pause();
      // The framework fails this test when the timer of the pause is left.
      unawaited(db.close());
      await tester.pump();
      expect(source.hasListener, isFalse);
    });

    test('a read that was cancelled is forgotten by the database', () async {
      final db = openTestDatabase();
      final source = _CountedCancels();
      await keepReadErrors(db, source).listen(null).cancel();
      expect(source.cancels, 1);
      await db.close();
      expect(source.cancels, 1);
    });
  });

  group('a provider that watches a table that cannot be read', () {
    late AppDatabase db;
    late ProviderContainer container;
    late ProviderUpdates updates;

    setUp(() {
      db = openTestDatabase();
      updates = ProviderUpdates();
      container = ProviderContainer(
        observers: [updates],
        overrides: [appDatabaseProvider.overrideWithValue(db)],
      );
    });
    tearDown(() async {
      container.dispose();
      await db.close();
    });

    for (final (name, table, listen) in [
      (
        'the journal list',
        'custom_substance',
        (ProviderContainer c) => c.listen(journalListSourceProvider, (_, _) {}),
      ),
      (
        'the calendar',
        'ingestion',
        (ProviderContainer c) => c.listen(calendarSourceProvider, (_, _) {}),
      ),
      (
        'the stats',
        'ingestion',
        (ProviderContainer c) => c.listen(statsJournalProvider, (_, _) {}),
      ),
    ]) {
      test(
        '$name does not read it in a loop',
        timeout: const Timeout(Duration(seconds: 30)),
        () async {
          await hideTable(db, table);
          listen(container);
          expect(await updates.during(updateWindow), lessThan(maxUpdates));
        },
      );
    }

    test('the stream still follows its table after an error', () async {
      await hideTable(db, 'setting');
      final events = <Object>[];
      final subscription = SettingsRepository(db)
          .watch(SettingKey.journalView)
          .listen((read) => events.add(read.value), onError: events.add);
      addTearDown(subscription.cancel);
      await pumpEventQueue();
      expect(events, hasLength(1));
      subscription
        ..pause()
        ..resume();
      await pumpEventQueue();
      expect(events, hasLength(1));
      await showTable(db, 'setting');
      db.notifyUpdates({TableUpdate.onTable(db.settings)});
      await pumpEventQueue();
      expect(events.skip(1), [JournalView.list]);
    });
  });
}

/// A stream that counts how often its subscription is cancelled.
final class _CountedCancels extends Stream<int> {
  int cancels = 0;

  @override
  StreamSubscription<int> listen(
    void Function(int event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) => _CountedCancel(this);
}

final class _CountedCancel extends Fake implements StreamSubscription<int> {
  new(this._stream);

  final _CountedCancels _stream;

  @override
  Future<void> cancel() async => _stream.cancels++;
}
