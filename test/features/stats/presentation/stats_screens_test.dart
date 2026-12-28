// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/time/clock.dart';
import 'package:zadrya/core/time/time_providers.dart';
import 'package:zadrya/core/time/time_zones.dart';
import 'package:zadrya/features/journal/application/journal_providers.dart';
import 'package:zadrya/features/journal/domain/models/ingestion.dart';
import 'package:zadrya/features/stats/presentation/stats_screen.dart';
import 'package:zadrya/features/stats/presentation/stats_widgets.dart';

import '../../../pump_app.dart';
import '../stats_test_data.dart';

Future<void> openStats(
  WidgetTester tester, {
  String location = '/stats',
  List<Ingestion>? ingestions,
  List<ReadProblem> problems = const [],
  Object? failure,
  DeviceZone zone = const DeviceZone('Europe/Madrid'),
  double textScale = 1,
  List<Override>? overrides,
}) async {
  tester.view
    ..physicalSize = const Size(400, 2400)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await pumpApp(
    tester,
    dataset: statsDataset,
    textScale: textScale,
    overrides:
        overrides ??
        statsOverrides(
          ingestions: ingestions,
          problems: problems,
          failure: failure,
          zone: zone,
        ),
  );
  GoRouter.of(tester.element(find.byType(NavigationBar))).go(location);
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(initializeTimeZoneDatabase);

  group('overview', () {
    testWidgets('lists each substance with its count and totals', (
      tester,
    ) async {
      await openStats(tester);
      expect(find.text('MDMA'), findsOneWidget);
      expect(find.text('3 doses'), findsOneWidget);
      expect(find.text('on 3 days, in 2 experiences'), findsOneWidget);
      expect(find.text('270 mg, includes estimated doses'), findsOneWidget);
      expect(find.text('Herb'), findsOneWidget);
      expect(find.text('3 g'), findsOneWidget);
      expect(find.text('2 × Spoon (custom unit)'), findsOneWidget);
      expect(find.text('150 mL'), findsOneWidget);
      // Never "safe": the framing note is always there.
      expect(
        find.textContaining('not a limit, a target or a safe amount'),
        findsOneWidget,
      );
      expect(find.textContaining('still in progress'), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    testWidgets('shows unknown doses next to the total, never as zero', (
      tester,
    ) async {
      await openStats(tester);
      await tester.tap(find.text('12 months'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          '370 mg, includes estimated doses, '
          'plus 1 dose of unknown amount, not added',
        ),
        findsOneWidget,
      );
    });

    testWidgets('unknown doses without a unit name none, never a blank', (
      tester,
    ) async {
      await openStats(
        tester,
        ingestions: [
          statsIngestion(
            90,
            'Ketamine',
            DateTime.utc(2026, 12, 9, 20),
            units: '',
          ),
        ],
      );
      expect(find.textContaining('Unknown dose'), findsWidgets);
      expect(find.textContaining('Unknown amount in'), findsNothing);
      expect(find.textContaining('an unknown unit'), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the calendar year steps between years with doses', (
      tester,
    ) async {
      await openStats(tester);
      await tester.tap(find.text('Year'));
      await tester.pumpAndSettle();
      expect(find.text('Year 2026'), findsOneWidget);
      final previous = find.widgetWithIcon(IconButton, Icons.chevron_left);
      expect(tester.widget<IconButton>(previous).onPressed, isNull);
    });

    testWidgets('the chart has a summary and a table instead on demand', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await openStats(tester);
      expect(
        find.bySemanticsLabel(RegExp('^Bar chart, 30 bars from Nov 12 to')),
        findsWidgets,
      );
      await tester.tap(find.text('Show as a table').first);
      await tester.pumpAndSettle();
      expect(find.byType(Table), findsOneWidget);
      expect(find.text('Dec 11 (in progress)'), findsWidgets);
      expect(find.text('Show as a chart'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('the consumer filter shows one companion only', (tester) async {
      await openStats(tester);
      await tester.tap(find.byType(DropdownMenu<String?>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Alex').last);
      await tester.pumpAndSettle();
      expect(find.text('1 dose'), findsOneWidget);
      expect(find.text('Herb'), findsNothing);
    });

    testWidgets('an empty journal says so', (tester) async {
      await openStats(tester, ingestions: const []);
      expect(find.text('No doses logged in this period.'), findsOneWidget);
    });

    testWidgets('a failed read shows an error and no stats', (tester) async {
      await openStats(tester, failure: StateError('read failed'));
      expect(
        find.text(
          'The journal could not be read, so no stats or tolerance are shown.',
        ),
        findsOneWidget,
      );
      expect(find.text('MDMA'), findsNothing);
    });

    testWidgets('rows that could not be read are reported', (tester) async {
      await openStats(tester, problems: [ZoneReadAsUtc(statsId(1))]);
      expect(
        find.textContaining('1 journal entry could not be read'),
        findsOneWidget,
      );
    });

    testWidgets('a device zone that cannot be read is reported', (
      tester,
    ) async {
      await openStats(tester, zone: DeviceZone.utcFallback);
      expect(
        find.textContaining('dates and times are taken in UTC'),
        findsOneWidget,
      );
    });

    testWidgets('opens the history and tolerance of a substance', (
      tester,
    ) async {
      await openStats(tester);
      await tester.tap(find.text('History and tolerance').first);
      await tester.pumpAndSettle();
      expect(find.text('Estimated tolerance'), findsOneWidget);
      expect(find.byType(StatsScreen), findsNothing);
    });
  });

  group('substance', () {
    testWidgets('lists the history newest first with the time between', (
      tester,
    ) async {
      await openStats(tester, location: '/stats/substance/MDMA');
      expect(find.text('2 h 30 min after the previous dose'), findsOneWidget);
      expect(find.text('First logged dose'), findsOneWidget);
      expect(find.text('120 mg (estimate), Oral'), findsOneWidget);
      expect(find.text('Unknown dose, Oral'), findsOneWidget);
      expect(find.text('0.1 g, Oral'), findsOneWidget);
    });

    testWidgets('shows the estimate with every caveat', (tester) async {
      await openStats(tester, location: '/stats/substance/MDMA');
      expect(find.textContaining('may be lower than shown'), findsOneWidget);
      expect(find.textContaining('not a measurement'), findsOneWidget);
      expect(
        find.textContaining('with prolonged and repeated use'),
        findsOneWidget,
      );
      expect(find.textContaining('never protection'), findsOneWidget);
      expect(
        find.text('Now, from its own doses: 99% not yet recovered (estimate)'),
        findsOneWidget,
      );
      expect(find.text('With cross-tolerance from its classes'), findsWidgets);
      expect(
        find.textContaining('Recovery time uncertain: assume no tolerance'),
        findsWidgets,
      );
    });

    testWidgets('no recovery times is "no data", never zero', (tester) async {
      await openStats(tester, location: '/stats/substance/Ketamine');
      expect(
        find.textContaining('That does not mean there is no tolerance.'),
        findsOneWidget,
      );
      expect(find.textContaining('Now:'), findsNothing);
      expect(
        find.text(
          'The dataset lists no cross-tolerance class for this substance.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('a custom substance is not in the dataset', (tester) async {
      await openStats(tester, location: '/stats/substance/${customHerb.id}');
      expect(find.text('Herb'), findsOneWidget);
      expect(find.textContaining('not in the dataset'), findsOneWidget);
      expect(find.text('2 × Spoon (custom unit), Oral'), findsOneWidget);
    });

    testWidgets('a companion sees only their own doses', (tester) async {
      await openStats(tester, location: '/stats/substance/MDMA?consumer=Alex');
      expect(find.text('Whose doses: Alex'), findsOneWidget);
      expect(find.text('First logged dose'), findsOneWidget);
      expect(find.text('80 mg, Oral'), findsOneWidget);
    });

    testWidgets('opens a cross-tolerance class', (tester) async {
      await openStats(tester, location: '/stats/substance/MDMA');
      await tester.scrollUntilVisible(find.text('Serotonergic'), 200);
      await tester.tap(find.text('Serotonergic'));
      await tester.pumpAndSettle();
      expect(find.text('Cross-tolerance class: Serotonergic'), findsOneWidget);
      expect(
        find.text('Doses of every substance in the class'),
        findsOneWidget,
      );
    });
  });

  testWidgets('an unknown class has its own "no data" wording', (tester) async {
    await openStats(tester, location: '/stats/class/nope');
    expect(
      find.textContaining('this cross-tolerance class is not in the dataset'),
      findsOneWidget,
    );
  });

  group('review', () {
    testWidgets('only a class member taken: own and cross apart', (
      tester,
    ) async {
      await openStats(
        tester,
        location: '/stats/substance/MDMA',
        ingestions: [
          statsIngestion(
            80,
            'Ayahuasca',
            DateTime.utc(2026, 12, 8, 20),
            units: 'mL',
          ),
        ],
      );
      expect(
        find.text(
          'Now, from its own doses: no estimated tolerance. '
          'This does not make any dose safe.',
        ),
        findsOneWidget,
      );
      expect(
        find.textContaining(
          RegExp(r'^With cross-tolerance from its classes: \d+%'),
        ),
        findsOneWidget,
      );
      expect(
        find.text(
          'When tolerance to Ayahuasca develops, according to the dataset: '
          'almost immediately after ingestion',
        ),
        findsOneWidget,
      );
    });

    testWidgets('the class screen lists every build-up wording', (
      tester,
    ) async {
      await openStats(tester, location: '/stats/class/serotonergic');
      expect(
        find.textContaining('When tolerance to MDMA develops'),
        findsOneWidget,
      );
      expect(
        find.textContaining('When tolerance to Ayahuasca develops'),
        findsOneWidget,
      );
    });

    testWidgets('now moves while the tab stays open', (tester) async {
      final clock = FixedClock(statsNow);
      await openStats(
        tester,
        location: '/stats/substance/MDMA',
        overrides: statsOverrides(clock: clock),
      );
      expect(
        find.text('Now, from its own doses: 99% not yet recovered (estimate)'),
        findsOneWidget,
      );
      clock.advance(const Duration(days: 45));
      await tester.pump(currentTimeTick);
      await tester.pumpAndSettle();
      expect(
        find.text('Now, from its own doses: 24% not yet recovered (estimate)'),
        findsOneWidget,
      );
    });

    testWidgets('now is read again when the tab is shown again', (
      tester,
    ) async {
      final clock = FixedClock(statsNow);
      await openStats(
        tester,
        location: '/stats/substance/MDMA',
        overrides: statsOverrides(clock: clock),
      );
      Future<void> show(String tab) async {
        await tester.tap(find.widgetWithText(NavigationDestination, tab));
        await tester.pumpAndSettle();
      }

      await show('Guides');
      clock.advance(const Duration(days: 45));
      await show('Stats');
      expect(
        find.text('Now, from its own doses: 24% not yet recovered (estimate)'),
        findsOneWidget,
      );
    });

    testWidgets('reads the clock and the zone again when the app resumes', (
      tester,
    ) async {
      final clock = FixedClock(statsNow);
      final zones = ChangingDeviceTimeZone(const DeviceZone('Europe/Madrid'));
      await openStats(
        tester,
        location: '/stats/substance/MDMA',
        overrides: statsOverrides(clock: clock, deviceTimeZone: zones),
      );
      expect(
        find.text('Now, from its own doses: 99% not yet recovered (estimate)'),
        findsOneWidget,
      );
      expect(find.textContaining('time zone could not be read'), findsNothing);
      final reads = zones.reads;

      // Time passes and the device's zone changes while the app is in the
      // background; no tick of the stats clock comes in between.
      clock.advance(const Duration(days: 45));
      zones.zone = DeviceZone.utcFallback;
      [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
      ].forEach(tester.binding.handleAppLifecycleStateChanged);
      await tester.pump();
      expect(
        find.text('Now, from its own doses: 99% not yet recovered (estimate)'),
        findsOneWidget,
        reason: 'nothing is read again before the app resumes',
      );
      [
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ].forEach(tester.binding.handleAppLifecycleStateChanged);
      await tester.pumpAndSettle();

      expect(zones.reads, greaterThan(reads));
      expect(
        find.text('Now, from its own doses: 24% not yet recovered (estimate)'),
        findsOneWidget,
      );
      expect(find.textContaining('time zone could not be read'), findsWidgets);
    });

    testWidgets('a total chart per unit, with its summary', (tester) async {
      final semantics = tester.ensureSemantics();
      await openStats(tester);
      expect(find.text('Total in mg per day'), findsWidgets);
      expect(find.text('Total in Spoon per day'), findsOneWidget);
      expect(find.text('Total in mL per day'), findsOneWidget);
      expect(
        find.bySemanticsLabel(
          RegExp(
            '^Bar chart of the total in mg, 30 bars from Nov 12 to '
            r'Dec 11 \(in progress\)\. Highest bar: 120 mg\. '
            r'1 bar includes estimated doses\.$',
          ),
        ),
        findsOneWidget,
      );
      expect(find.textContaining('≈ under a bar'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('unknown doses are marked on their bar', (tester) async {
      await openStats(
        tester,
        ingestions: [
          statsIngestion(90, 'MDMA', DateTime.utc(2026, 12, 9, 20)),
          statsIngestion(91, 'MDMA', DateTime.utc(2026, 12, 9, 21), dose: 50),
        ],
      );
      expect(find.text('?'), findsOneWidget);
      expect(find.textContaining('? under a bar'), findsOneWidget);
    });

    testWidgets('a bar in progress with only unknown doses is a dashed stub, '
        'not an empty bar', (tester) async {
      await openStats(
        tester,
        ingestions: [
          // Today, the bar in progress: one dose of unknown amount.
          statsIngestion(90, 'MDMA', DateTime.utc(2026, 12, 11, 8)),
          statsIngestion(91, 'MDMA', DateTime.utc(2026, 12, 9, 21), dose: 50),
        ],
      );
      final chart = tester.widget<BarChart>(find.byType(BarChart).at(1));
      final today = chart.data.barGroups.last.barRods.single;
      expect(today.borderDashArray, isNotNull, reason: 'still in progress');
      expect(
        today.toY,
        50 * StatsBarChart.unknownOnlyHeight,
        reason: 'the unknown-only stub, not the empty in-progress height',
      );
      expect(find.text('?'), findsOneWidget);
    });

    testWidgets('a total chart of unknown doses only shows no axis amount', (
      tester,
    ) async {
      await openStats(
        tester,
        ingestions: [statsIngestion(90, 'MDMA', DateTime.utc(2026, 12, 9, 20))],
      );
      final chart = find.byType(BarChart).at(1);
      final rods = [
        for (final group in tester.widget<BarChart>(chart).data.barGroups)
          group.barRods.single,
      ];
      expect(rods.where((r) => r.toY > 0 && r.borderDashArray == null), [
        isA<BarChartRodData>(),
      ]);
      final labels = [
        for (final text in tester.widgetList<Text>(
          find.descendant(of: chart, matching: find.byType(Text)),
        ))
          ?text.data,
      ].where((t) => t.isNotEmpty && t != '?').toList();
      expect(labels, ['0'], reason: 'only the zero line is labelled');
    });

    testWidgets('a total chart of unknown doses only names no highest bar '
        'and draws no top grid line', (tester) async {
      final handle = tester.ensureSemantics();
      await openStats(
        tester,
        ingestions: [statsIngestion(90, 'MDMA', DateTime.utc(2026, 12, 9, 20))],
      );
      expect(
        find.bySemanticsLabel(RegExp('No bar has a known amount')),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel(RegExp('Bar chart of the total.*Highest bar')),
        findsNothing,
      );
      final data = tester.widget<BarChart>(find.byType(BarChart).at(1)).data;
      expect(data.gridData.checkToShowHorizontalLine(0), isTrue);
      expect(data.gridData.checkToShowHorizontalLine(data.maxY), isFalse);
      handle.dispose();
    });

    testWidgets('a known dose of 0 next to unknown doses is a known amount: '
        'the highest bar is named and the axis keeps its top', (tester) async {
      final handle = tester.ensureSemantics();
      await openStats(
        tester,
        ingestions: [
          statsIngestion(90, 'MDMA', DateTime.utc(2026, 12, 8, 20)),
          statsIngestion(91, 'MDMA', DateTime.utc(2026, 12, 9, 21), dose: 0),
        ],
      );
      expect(
        find.bySemanticsLabel(RegExp('Bar chart of the total.*Highest bar')),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel(RegExp('No bar has a known amount')),
        findsNothing,
      );
      final data = tester.widget<BarChart>(find.byType(BarChart).at(1)).data;
      expect(data.gridData.checkToShowHorizontalLine(data.maxY), isTrue);
      handle.dispose();
    });

    testWidgets('a total chart with a known amount still names its highest '
        'bar and draws its top grid line', (tester) async {
      final handle = tester.ensureSemantics();
      await openStats(tester);
      expect(
        find.bySemanticsLabel(RegExp('Bar chart of the total.*Highest bar')),
        findsWidgets,
      );
      expect(
        find.bySemanticsLabel(RegExp('No bar has a known amount')),
        findsNothing,
      );
      final data = tester.widget<BarChart>(find.byType(BarChart).at(1)).data;
      expect(data.gridData.checkToShowHorizontalLine(data.maxY), isTrue);
      handle.dispose();
    });

    testWidgets('a bar of unknown doses only is drawn apart from zero', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await openStats(
        tester,
        ingestions: [
          statsIngestion(90, 'MDMA', DateTime.utc(2026, 12, 8, 20)),
          statsIngestion(91, 'MDMA', DateTime.utc(2026, 12, 9, 21), dose: 50),
        ],
      );
      // The frequency chart comes first; the total chart in mg is next.
      final chart = tester.widget<BarChart>(find.byType(BarChart).at(1));
      final rods = [
        for (final group in chart.data.barGroups) group.barRods.single,
      ];
      // Outlined and solid; the bar in progress is outlined and dashed.
      final unknownOnly = rods
          .where((r) => r.borderSide.width > 0 && r.borderDashArray == null)
          .toList();
      expect(unknownOnly, hasLength(1), reason: 'only Dec 8 is unknown only');
      expect(unknownOnly.single.toY, greaterThan(0));
      // The empty days stay at zero, unlike the unknown-only bar.
      expect(rods.where((r) => r.toY == 0), isNotEmpty);
      expect(find.text('?'), findsOneWidget);
      expect(
        find.textContaining('An outlined stub with ? under it'),
        findsOneWidget,
      );
      expect(find.textContaining('? under a bar: it also has'), findsNothing);
      expect(
        find.bySemanticsLabel(
          RegExp(
            r'Highest bar: 50 mg\. 1 bar has only doses of unknown amount: '
            r'it is drawn as an outlined stub, not as zero\.$',
          ),
        ),
        findsOneWidget,
      );
      semantics.dispose();
    });

    testWidgets('a large total keeps its axis label whole at 200 % text', (
      tester,
    ) async {
      await openStats(
        tester,
        textScale: 2,
        ingestions: [
          statsIngestion(95, 'MDMA', DateTime.utc(2026, 12, 9, 20)),
          statsIngestion(
            96,
            'MDMA',
            DateTime.utc(2026, 12, 9, 21),
            dose: 123456.25,
          ),
        ],
      );
      final label = find.text('123,456.25');
      expect(label, findsOneWidget);
      final paragraph = tester.renderObject<RenderParagraph>(label);
      expect(
        paragraph.size.width,
        greaterThanOrEqualTo(
          paragraph.getMaxIntrinsicWidth(double.infinity) - 0.5,
        ),
      );
      // The marker grows with the text, capped at 1.5.
      final marker = tester.widget<Text>(find.text('?'));
      expect(marker.textScaler!.scale(10), 15);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the current year ends at the current month', (tester) async {
      await openStats(
        tester,
        overrides: statsOverrides(
          clock: FixedClock(DateTime.utc(2026, 3, 15, 12)),
          ingestions: [
            statsIngestion(92, 'MDMA', DateTime.utc(2026, 2, 3, 20), dose: 80),
          ],
        ),
      );
      await tester.tap(find.text('Year'));
      await tester.pumpAndSettle();
      final chart = tester.widget<BarChart>(find.byType(BarChart).first);
      expect(chart.data.barGroups, hasLength(3));
      // March is in progress with no dose: its outline is still drawn.
      expect(chart.data.barGroups.last.barRods.single.toY, greaterThan(0));
      expect(find.text('Mar 2026 (in progress)'), findsWidgets);
      await tester.tap(find.text('Show as a table'));
      await tester.pumpAndSettle();
      expect(find.text('Mar 2026 (in progress)'), findsOneWidget);
      expect(find.text('Apr 2026'), findsNothing);
    });

    testWidgets('an unknown zone is reported and its times marked UTC', (
      tester,
    ) async {
      await openStats(
        tester,
        location: '/stats/substance/MDMA',
        zone: const DeviceZone('Mars/Olympus'),
        ingestions: [
          statsIngestion(
            93,
            'MDMA',
            DateTime.utc(2026, 12, 9, 20),
            dose: 80,
            zoneId: 'Mars/Phobos',
          ),
        ],
      );
      expect(
        find.textContaining('dates and times are taken in UTC'),
        findsOneWidget,
      );
      expect(
        find.textContaining('1 dose has a time zone this device does not know'),
        findsOneWidget,
      );
      expect(find.text('Dec 9, 2026 20:00 (UTC)'), findsOneWidget);
      expect(find.textContaining('(UTC) to '), findsWidgets);
    });

    testWidgets('companion spellings are folded into one', (tester) async {
      await openStats(
        tester,
        overrides: statsOverrides(
          companions: const ['Alex', 'alex ', '   '],
          ingestions: [
            statsIngestion(
              94,
              'MDMA',
              DateTime.utc(2026, 12, 9, 20),
              consumer: 'alex ',
            ),
          ],
        ),
      );
      await tester.tap(find.byType(DropdownMenu<String?>));
      await tester.pumpAndSettle();
      expect(find.text('alex '), findsNothing);
      await tester.tap(find.text('Alex').last);
      await tester.pumpAndSettle();
      expect(find.text('1 dose'), findsOneWidget);
    });

    testWidgets("the consumer picker shows the journal's spelling, not the "
        "rows' own", (tester) async {
      await openStats(
        tester,
        overrides: statsOverrides(
          // The default list is the journal's: as for ten rows of "Alex"
          // and one of "ALEX".
          ingestions: [
            statsIngestion(
              95,
              'MDMA',
              DateTime.utc(2026, 12, 9, 20),
              consumer: 'ALEX',
            ),
          ],
        ),
      );
      await tester.tap(find.byType(DropdownMenu<String?>));
      await tester.pumpAndSettle();
      expect(find.text('ALEX'), findsNothing);
      await tester.tap(find.text('Alex').last);
      await tester.pumpAndSettle();
      expect(find.text('1 dose'), findsOneWidget);
    });

    testWidgets('many doses still build', (tester) async {
      await openStats(
        tester,
        location: '/stats/substance/MDMA',
        ingestions: [
          for (var i = 0; i < 3000; i++)
            statsIngestion(
              200 + i,
              'MDMA',
              DateTime.utc(2025).add(Duration(hours: 5 * i)),
              dose: 50,
              experience: i,
            ),
        ],
      );
      expect(find.text('Estimated tolerance'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    for (final (name, overrides) in [
      ('custom units', statsOverrides(customUnitsFailure: StateError('x'))),
      ('companions', statsOverrides(companionsFailure: StateError('x'))),
    ]) {
      testWidgets('a failed read of $name shows an error', (tester) async {
        await openStats(tester, overrides: overrides);
        expect(find.textContaining('could not be read'), findsOneWidget);
        expect(find.text('MDMA'), findsNothing);
      });
    }

    testWidgets('an error after data replaces the stats', (tester) async {
      final reads = StreamController<JournalRead<Ingestion>>();
      addTearDown(reads.close);
      reads.add(JournalRead(statsIngestions));
      await openStats(
        tester,
        overrides: statsOverrides(ingestionStream: reads.stream),
      );
      expect(find.text('MDMA'), findsOneWidget);
      reads.addError(StateError('read failed'));
      await tester.pumpAndSettle();
      expect(find.textContaining('could not be read'), findsOneWidget);
      expect(find.text('MDMA'), findsNothing);
    });
  });

  testWidgets('no overflow at 200 % text', (tester) async {
    await openStats(tester, textScale: 2);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Show as a table').first);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
