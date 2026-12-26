// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderObserver, ProviderObserverContext;
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/core/time/clock.dart';
import 'package:zadrya/core/time/time_providers.dart';
import 'package:zadrya/core/time/time_zones.dart';
import 'package:zadrya/features/journal/application/calendar_providers.dart';
import 'package:zadrya/features/onboarding/application/app_database_provider.dart';

import '../../../pump_app.dart';
import '../data/journal_test_support.dart';

/// The calendar's "now": 2026-12-11 at 21:00 in Madrid, the device's zone.
final calendarNow = DateTime.utc(2026, 12, 11, 20);

/// A canonical UUIDv7 for a test row.
String testId(String kind, int n) =>
    '019ad2a0-0000-7000-8000-${kind.padRight(4, '0')}'
    '${n.toString().padLeft(8, '0')}';

/// Inserts an experience.
Future<String> addExperience(AppDatabase db, int n, {String title = ''}) async {
  final id = testId('e', n);
  await db
      .into(db.experiences)
      .insert(
        ExperiencesCompanion.insert(
          id: id,
          title: Value(title),
          createdAt: 0,
          sortAt: 0,
        ),
      );
  return id;
}

var _ingestions = 0;

/// Inserts an ingestion, as the logging screen would store it.
Future<void> addIngestion(
  AppDatabase db,
  String experienceId,
  String substance,
  String startAt, {
  double? dose = 100,
  String route = 'oral',
  String zone = 'Europe/Madrid',
  String? consumer,
  bool isEstimate = false,
  String? customUnitId,
}) => db
    .into(db.ingestions)
    .insert(
      IngestionsCompanion.insert(
        id: testId('a', ++_ingestions),
        experienceId: experienceId,
        substanceRef: substance,
        route: route,
        dose: Value(dose),
        units: 'mg',
        isEstimate: Value(isEstimate),
        startAt: DateTime.parse(startAt).millisecondsSinceEpoch,
        tz: zone,
        consumerName: Value(consumer),
        customUnitId: Value(customUnitId),
      ),
    );

/// [count] ingestions of four substances, one every 4 h backwards from
/// [calendarNow], in experiences of 3 ingestions: about a year of heavy use
/// for 2000.
Future<void> seedMany(AppDatabase db, int count) async {
  const substances = ['Caffeine', 'MDMA', 'Ketamine', 'Kava'];
  await db.batch((batch) {
    for (var i = 0; i < count; i++) {
      final experience = testId('e', 1000 + i ~/ 3);
      if (i % 3 == 0) {
        batch.insert(
          db.experiences,
          ExperiencesCompanion.insert(id: experience, createdAt: 0, sortAt: 0),
        );
      }
      batch.insert(
        db.ingestions,
        IngestionsCompanion.insert(
          id: testId('b', i),
          experienceId: experience,
          substanceRef: substances[i % substances.length],
          route: 'oral',
          units: 'mg',
          startAt: calendarNow
              .subtract(Duration(hours: 4 * (i + 1)))
              .millisecondsSinceEpoch,
          tz: 'Europe/Madrid',
        ),
      );
    }
  });
}

/// December 2026 as the goldens show it:
/// - December 2: one dose of caffeine;
/// - December 5 at 22:30 in Madrid: MDMA, whose effects last past midnight,
///   so December 6 shows it as a continuation, and caffeine for Alex;
/// - December 8: three ingestions of two substances;
/// - December 11: five substances, so three dots and "+2".
Future<void> seedDecember(AppDatabase db) async {
  final e1 = await addExperience(db, 1);
  await addIngestion(db, e1, 'Caffeine', '2026-12-02T08:00:00Z', dose: 80);
  final e2 = await addExperience(db, 2, title: 'Night out');
  await addIngestion(db, e2, 'MDMA', '2026-12-05T21:30:00Z');
  await addIngestion(
    db,
    e2,
    'Caffeine',
    '2026-12-05T21:00:00Z',
    dose: 80,
    consumer: 'Alex',
  );
  final e3 = await addExperience(db, 3);
  await addIngestion(db, e3, 'Caffeine', '2026-12-08T08:00:00Z', dose: 80);
  await addIngestion(db, e3, 'Caffeine', '2026-12-08T11:00:00Z', dose: 80);
  await addIngestion(
    db,
    e3,
    'Ketamine',
    '2026-12-08T12:00:00Z',
    dose: 30,
    isEstimate: true,
  );
  final e4 = await addExperience(db, 4);
  for (final (substance, hour) in [
    ('Caffeine', 8),
    ('Ketamine', 10),
    ('Ayahuasca', 12),
    ('Tramadol', 13),
    ('Kava', 14),
  ]) {
    await addIngestion(
      db,
      e4,
      substance,
      '2026-12-11T${hour.toString().padLeft(2, '0')}:00:00Z',
      dose: null,
    );
  }
  await db
      .into(db.substanceColors)
      .insert(
        SubstanceColorsCompanion.insert(
          substanceRef: 'MDMA',
          colorArgb: 0xFFE57373,
        ),
      );
}

/// Pumps the app over [db] at [calendarNow] and opens the calendar, on a
/// surface tall enough for the month and its notices unless the test set
/// its own.
Future<void> pumpCalendar(
  WidgetTester tester,
  AppDatabase db, {
  Locale locale = const Locale('en', 'US'),
  Brightness brightness = Brightness.dark,
  double textScale = 1,
  List<Override> overrides = const [],
  List<ProviderObserver> observers = const [],
}) async {
  if (tester.view.physicalSize == const Size(2400, 1800)) {
    tester.view.physicalSize = const Size(1200, 2400);
    addTearDown(tester.view.reset);
  }
  await pumpApp(
    tester,
    locale: locale,
    brightness: brightness,
    textScale: textScale,
    observers: observers,
    overrides: [
      appDatabaseProvider.overrideWithValue(db),
      clockProvider.overrideWithValue(FixedClock(calendarNow)),
      deviceTimeZoneProvider.overrideWithValue(const _Madrid()),
      ...overrides,
    ],
  );
  // Unmount before the database closes: drift closes its stream queries on
  // a zero-length timer, which only runs while the test pumps.
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(Duration.zero);
  });
  GoRouter.of(tester.element(find.byType(NavigationBar)))
      .go('/journal/calendar');
  await tester.pumpAndSettle();
}

/// A fresh in-memory journal, closed after the test.
AppDatabase calendarDatabase() {
  final db = openTestDatabase();
  addTearDown(db.close);
  return db;
}

final class _Madrid implements DeviceTimeZone {
  const new();

  @override
  Future<DeviceZone> current() async => const DeviceZone('Europe/Madrid');
}

/// Counts how many times the calendar gathered the journal
/// ([calendarSourceProvider]) and computed a month grid
/// ([calendarMonthGridProvider]), from the providers' own events, so the
/// app keeps no test counters. A provider is built when it is added, and
/// built again after each dispose that does not unmount it (a rebuild or an
/// invalidation), whether or not its new value differs.
final class CalendarBuilds extends ProviderObserver {
  int _sourceAdds = 0;
  int _sourceDisposes = 0;
  int _sourceUnmounts = 0;
  int _monthAdds = 0;
  int _monthDisposes = 0;
  int _monthUnmounts = 0;

  /// The builds of the source.
  int get sources => _sourceAdds + _sourceDisposes - _sourceUnmounts;

  /// The builds of month grids, each month the first time and again
  /// whenever it is rebuilt or built anew after being dropped.
  int get months => _monthAdds + _monthDisposes - _monthUnmounts;

  bool _isMonth(ProviderObserverContext context) =>
      context.provider.from == calendarMonthGridProvider;

  bool _isSource(ProviderObserverContext context) =>
      context.provider == calendarSourceProvider;

  @override
  void didAddProvider(ProviderObserverContext context, Object? value) {
    if (_isMonth(context)) _monthAdds++;
    if (_isSource(context)) _sourceAdds++;
  }

  @override
  void didDisposeProvider(ProviderObserverContext context) {
    if (_isMonth(context)) _monthDisposes++;
    if (_isSource(context)) _sourceDisposes++;
  }

  @override
  void didUnmountProvider(ProviderObserverContext context) {
    if (_isMonth(context)) _monthUnmounts++;
    if (_isSource(context)) _sourceUnmounts++;
  }
}
