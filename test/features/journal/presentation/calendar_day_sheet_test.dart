// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/app.dart';
import 'package:zadrya/features/journal/application/calendar_providers.dart';
import 'package:zadrya/features/journal/domain/models/experience.dart';
import 'package:zadrya/features/journal/presentation/calendar_sheets.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

/// An empty day: the sheet must say "nothing" only when the read worked.
final CalendarDay emptyDay = CalendarDay(
  date: DateTime.utc(2026, 12, 3),
  isInMonth: true,
  substances: const [],
  experiences: const [],
  intensity: 0,
  hasUnresolvedZone: false,
);

Future<void> pumpSheet(WidgetTester tester, List<Override> overrides) =>
    tester.pumpWidget(
      ProviderScope(
        overrides: overrides,
        child: MaterialApp(
          localizationsDelegates: ZadryaApp.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: CalendarDaySheet(
              day: emptyDay,
              filter: CalendarFilter(),
              onOpenExperience: (_) {},
            ),
          ),
        ),
      ),
    );

Override lookups() => calendarExperiencesProvider.overrideWith(
  (ref) async => (byId: const <String, Experience>{}, isComplete: true),
);

void main() {
  testWidgets('a read still loading shows progress, not "nothing"', (
    tester,
  ) async {
    final pending = Completer<CalendarSource>();
    await pumpSheet(tester, [
      calendarSourceProvider.overrideWith((ref) => pending.future),
      lookups(),
    ]);
    await tester.pump();
    expect(find.bySemanticsLabel('Loading the calendar'), findsOneWidget);
    expect(find.text('Nothing logged this day.'), findsNothing);
  });

  testWidgets('a failed read says so and offers to read again', (tester) async {
    var reads = 0;
    await pumpSheet(tester, [
      calendarSourceProvider.overrideWith((ref) async {
        reads++;
        throw StateError('unreadable');
      }),
      lookups(),
    ]);
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Your journal could not be read, so this day is not shown. It may '
        'not be empty.',
      ),
      findsOneWidget,
    );
    expect(find.text('Nothing logged this day.'), findsNothing);
    final before = reads;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(reads, greaterThan(before));
  });

  testWidgets('a day the read found empty says nothing was logged', (
    tester,
  ) async {
    await pumpSheet(tester, [
      calendarSourceProvider.overrideWith(
        (ref) async => CalendarSource(
          ingestions: const [],
          activeUntil: const {},
          problems: const [],
          durationsUnavailable: false,
        ),
      ),
      lookups(),
    ]);
    await tester.pumpAndSettle();
    expect(find.text('Nothing logged this day.'), findsOneWidget);
  });
}
