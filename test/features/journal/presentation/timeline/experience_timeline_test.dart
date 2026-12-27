// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;
import 'package:zadrya/core/domain/substance_colors.dart';
import 'package:zadrya/core/theme/app_theme.dart';
import 'package:zadrya/core/widgets/substance_dot.dart';
import 'package:zadrya/features/journal/domain/models/timed_note.dart';
import 'package:zadrya/features/journal/presentation/timeline/experience_timeline.dart';
import 'package:zadrya/features/journal/presentation/timeline/timeline_painter.dart';
import 'package:zadrya/features/journal/presentation/timeline/timeline_scene.dart';

import 'timeline_scenarios.dart';

/// The plot's semantics: the node with the adjust actions.
final SemanticsFinder plot = find.semantics.byAction(SemanticsAction.increase);

/// The plot's semantics node.
SemanticsNode plotNode(WidgetTester tester) => plot.evaluate().single;

/// The painter of the curves.
TimelinePainter painterOf(WidgetTester tester) => tester
    .widgetList<CustomPaint>(find.byType(CustomPaint))
    .map((w) => w.painter)
    .whereType<TimelinePainter>()
    .single;

void main() {
  setUpAll(tz_data.initializeTimeZones);

  testWidgets('the summary names each curve, its peak, its latest end and '
      'now (docs/adr/0031-timeline-painter.md, Accessibility)', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpTimeline(tester, scenarios()['single']!);
    final label = plotNode(tester).label;
    expect(label, contains('Timeline from 9:00 PM to 2:20 AM.'));
    expect(
      label,
      contains(
        '1. Alpha, Oral: peak 10:00 PM to 11:30 PM; effects can '
        'last until 2:20 AM.',
      ),
    );
    expect(label, contains('Now: 10:40 PM.'));
    expect(plotNode(tester).hint, contains('15-minute steps'));
    handle.dispose();
  });

  testWidgets('dragging reads the percent of peak, its range and the '
      'equivalent dose', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpTimeline(tester, scenarios()['single']!);
    expect(find.textContaining('Drag along the timeline'), findsOneWidget);

    // Drag to 21:45, halfway up the come-up (test/fixtures/journal/
    // timeline.json, reading 'on the come-up').
    final scene = painterOf(tester).scene;
    final area = tester.getRect(find.byType(GestureDetector).last);
    final plotTop = tester.getRect(find.byType(CustomPaint).first).top;
    final gesture = await tester.startGesture(
      area.topLeft + const Offset(200, 60),
    );
    await gesture.moveTo(area.topLeft + Offset(scene.xOf(at(45)), 60));
    await gesture.up();
    await tester.pump();
    expect(find.text('Reading at 9:45\u202fPM'), findsOneWidget);
    expect(find.text('50 % of peak (shading 13 % to 100 %)'), findsOneWidget);
    expect(find.text('Equivalent dose: 50 mg'), findsOneWidget);
    expect(plotNode(tester).value, contains('Reading at 9:45\u202fPM'));
    // The readout is below the plot: the plot does not move.
    expect(tester.getRect(find.byType(CustomPaint).first).top, plotTop);
    handle.dispose();
  });

  testWidgets('the adjust actions move the reading in 15-minute steps from '
      'now', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpTimeline(tester, scenarios()['single']!);
    tester.semantics.increase(plot);
    await tester.pump();
    // Now is 22:40; one step later is 22:55, at 100 % of the peak.
    expect(plotNode(tester).value, contains('Reading at 10:55 PM'));
    expect(plotNode(tester).value, contains('100 % of peak'));
    expect(plotNode(tester).value, contains('Equivalent dose: 100 mg'));
    tester.semantics.decrease(plot);
    tester.semantics.decrease(plot);
    await tester.pump();
    expect(plotNode(tester).value, contains('Reading at 10:25 PM'));
    handle.dispose();
  });

  testWidgets('a planned redose is read from its start, as its own line', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await pumpTimeline(tester, scenarios()['redose']!);
    // From now (23:00) to 23:45, past the planned start at 23:30.
    for (var i = 0; i < 3; i++) {
      tester.semantics.increase(plot);
    }
    await tester.pump();
    expect(plotNode(tester).value, contains('With the planned redose:'));
    expect(plotNode(tester).label, contains('1. Alpha, Oral: planned for'));
    expect(
      find.text('Planned redose: dashed curve and hollow marker.'),
      findsOneWidget,
    );
    expect(find.text('Note, 10:30 PM: Warm and talkative'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('missing data shows the reason, never a reading, and an '
      'approximate curve says so', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpTimeline(tester, scenarios()['missing']!);
    expect(
      find.textContaining('No duration data for this substance and route.'),
      findsOneWidget,
    );
    expect(
      find.textContaining('this does not mean the effects are short or over'),
      findsOneWidget,
    );
    expect(find.textContaining('Approximate curve (dotted)'), findsOneWidget);
    final label = plotNode(tester).label;
    expect(label, contains('2. Delta, Oral: no curve; ingestions at'));
    expect(label, contains('The curve of 1. Gamma, Oral is approximate.'));
    handle.dispose();
  });

  testWidgets('after the drawn curve, the readout says effects can last '
      'until the latest end', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpTimeline(tester, (
      series: seriesOf([ingestion('Epsilon', 0)]),
      now: at(500),
      notes: [],
    ));
    // Now (05:20) is after the drawn shape (ends at 02:20) and before
    // the latest end (13:00).
    tester.semantics.increase(plot);
    await tester.pump();
    final value = plotNode(tester).value;
    expect(
      value,
      contains(
        'Some effects are not drawn here and can last until Dec 2, '
        '1:00\u202fPM.',
      ),
    );
    expect(value, isNot(contains('Equivalent dose: 0 mg')));
    expect(
      plotNode(tester).label,
      contains(
        '1. Epsilon, Oral: effects can last past the drawn curve, until '
        'Dec 2, 1:00\u202fPM.',
      ),
    );
    expect(find.textContaining('Dotted line on the baseline'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('a planned redose past its drawn shape is flagged too', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await pumpTimeline(tester, (
      series: seriesOf([
        ingestion('Epsilon', 0),
        ingestion('Epsilon', 700, planned: true),
      ]),
      now: at(1100),
      notes: const [],
    ));
    // 21:00 + 1115 minutes: the planned dose's shape ended at 1020, its
    // effects can last until 700 + 960 = 1660 (00:40 on 3 December).
    tester.semantics.increase(plot);
    await tester.pump();
    expect(
      plotNode(tester).value,
      contains(
        'With the planned redose: 0 % of peak (shading 0 % to 0 %); Some '
        'effects are not drawn here and can last until Dec 3, '
        '12:40\u202fAM.',
      ),
    );
    // The real dose's end and the planned dose's end are named apart.
    final label = plotNode(tester).label;
    expect(
      label,
      contains(
        '1. Epsilon, Oral: effects can last past the drawn curve, until '
        'Dec 2, 1:00\u202fPM.',
      ),
    );
    expect(
      label,
      contains(
        '1. Epsilon, Oral: if the planned dose is taken, its effects can last '
        'past the drawn curve, until Dec 3, 12:40\u202fAM.',
      ),
    );
    expect(find.textContaining('Dotted line on the baseline'), findsOneWidget);
    expect(find.textContaining('Dashed line on the baseline'), findsOneWidget);
    expect(
      [for (final mark in painterOf(tester).scene.undrawn) mark.planned],
      [false, true],
    );
    handle.dispose();
  });

  testWidgets('without a known end, every text says at least until', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await pumpTimeline(tester, (
      series: seriesOf([
        ingestion('Gamma', 0),
        ingestion('Gamma', 700, planned: true),
      ]),
      now: at(1100),
      notes: const [],
    ));
    // At 21:00 + 1115 minutes the real dose's known phases are over too
    // (960), and its reading still says that the end is not known.
    tester.semantics.increase(plot);
    await tester.pump();
    final value = plotNode(tester).value;
    expect(
      value,
      contains(
        'Some effects are not drawn here. They can last at least until '
        'Dec 2, 1:00\u202fPM; when they end is not known.',
      ),
    );
    expect(
      value,
      contains(
        'With the planned redose: 0 % of peak (shading 0 % to 0 %); Some '
        'effects are not drawn here. They can last at least until Dec 3, '
        '12:40\u202fAM; when they end is not known.',
      ),
    );
    expect(value, isNot(contains('Equivalent dose: 0 mg')));
    final label = plotNode(tester).label;
    expect(
      label,
      contains(
        'effects can last past the drawn curve, at least until Dec 2, '
        '1:00\u202fPM; when they end is not known.',
      ),
    );
    expect(
      label,
      contains(
        '1. Gamma, Oral: if the planned dose is taken, its effects can last '
        'past the drawn curve, at least until Dec 3, 12:40\u202fAM; when '
        'they end is not known.',
      ),
    );
    expect(label, isNot(contains('curve, until')));
    expect(find.textContaining('Dotted arrow on the baseline'), findsOneWidget);
    expect(find.textContaining('Dashed arrow on the baseline'), findsOneWidget);
    expect(find.textContaining('line on the baseline'), findsNothing);
    expect(
      [for (final mark in painterOf(tester).scene.undrawn) mark.isEndKnown],
      [false, false],
    );
    handle.dispose();
  });

  testWidgets('without a known end, the Spanish text fits at 200 %', (
    tester,
  ) async {
    await pumpTimeline(
      tester,
      (series: seriesOf([ingestion('Gamma', 0)]), now: at(500), notes: []),
      locale: const Locale('es'),
      textScale: 2,
    );
    expect(tester.takeException(), isNull);
    expect(
      find.textContaining('al menos hasta su punta. No se sabe cuándo'),
      findsOneWidget,
    );
  });

  testWidgets("a companion's curve is apart and named everywhere, and the "
      "user's own is theirs alone", (tester) async {
    final handle = tester.ensureSemantics();
    await pumpTimeline(tester, (
      series: seriesOf([
        ingestion('Alpha', 0, consumer: 'alex'),
        ingestion('Alpha', 0),
        ingestion('Alpha', 150, dose: 50, planned: true),
      ]),
      now: at(100),
      notes: const [],
    ), consumerNameOf: (name) => name == 'alex' ? 'Alex' : name);
    const own = '1. Alpha, Oral, taken by me';
    const companion = '2. Alpha, Oral, taken by Alex';
    expect(find.text(own), findsOneWidget);
    expect(find.text(companion), findsOneWidget);
    final label = plotNode(tester).label;
    expect(label, contains('$own: peak'));
    expect(label, contains('$companion: peak'));
    // Only the user planned a dose.
    expect(label, contains('$own: planned'));
    expect(label, isNot(contains('$companion: planned')));

    tester.semantics.increase(plot);
    await tester.pump();
    // Each at the peak of their own 100 mg, never of 200 mg.
    final value = plotNode(tester).value;
    expect(
      value,
      contains(
        '$own\n100 % of peak (shading 75 % to 100 %)\n'
        'Equivalent dose: 100 mg\n$companion\n',
      ),
    );
    expect('Equivalent dose: 100 mg'.allMatches(value), hasLength(2));
    expect(find.text(own), findsNWidgets(2));
    expect(find.text(companion), findsNWidgets(2));
    handle.dispose();
  });

  testWidgets("the user's own curve and markers are painted last, over a "
      "companion's (docs/adr/0031-timeline-painter.md, Drawing)", (
    tester,
  ) async {
    await pumpTimeline(tester, (
      series: seriesOf([
        ingestion('Alpha', 0),
        ingestion('Alpha', 0, consumer: 'Alex'),
      ]),
      now: at(100),
      notes: const [],
    ));
    final painter = painterOf(tester);
    final style = painter.scene.style;
    // As 32 bits: a paint gives its color back rounded.
    final own = style.colorOf(0).toARGB32();
    final companion = style.colorOf(1).toARGB32();
    expect(own, isNot(companion));

    final canvas = TestRecordingCanvas();
    painter.paint(canvas, painter.scene.size);
    List<int> colorsOf(PaintingStyle paintingStyle) => [
      for (final call in canvas.invocations)
        if (call.invocation.memberName == #drawPath)
          if (call.invocation.positionalArguments[1] case final Paint paint
              when paint.style == paintingStyle &&
                  [own, companion].contains(paint.color.toARGB32()))
            paint.color.toARGB32(),
    ];
    // The curves, then the markers.
    expect(colorsOf(PaintingStyle.stroke), [companion, own]);
    expect(colorsOf(PaintingStyle.fill), [companion, own]);
  });

  testWidgets('another zone changes the clock times', (tester) async {
    final handle = tester.ensureSemantics();
    final key = GlobalKey();
    final scenario = scenarios()['single']!;
    await pumpTimeline(tester, scenario, key: key);
    final before = painterOf(tester).scene;
    expect(plotNode(tester).label, contains('Timeline from 9:00\u202fPM'));
    await pumpTimeline(tester, scenario, key: key, zone: 'Asia/Kolkata');
    expect(plotNode(tester).label, contains('Timeline from 1:30\u202fAM'));
    expect(identical(painterOf(tester).scene, before), isFalse);
    handle.dispose();
  });

  testWidgets('relative time labels count from the first ingestion', (
    tester,
  ) async {
    await pumpTimeline(tester, scenarios()['single']!);
    await tester.tap(find.text('Relative'));
    await tester.pumpAndSettle();
    final handle = tester.ensureSemantics();
    await tester.pump();
    expect(
      plotNode(tester).label,
      contains('Timeline from 0 min to +5 h 20 min.'),
    );
    expect(plotNode(tester).label, contains('Now: +1 h 40 min.'));
    handle.dispose();
  });

  testWidgets('Spanish uses its own words and 24-hour times', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpTimeline(
      tester,
      scenarios()['single']!,
      locale: const Locale('es'),
    );
    expect(plotNode(tester).label, contains('Línea temporal de 21:00 a 2:20.'));
    expect(find.text('Reloj'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('hidden notes are left out and an empty timeline says so', (
    tester,
  ) async {
    await pumpTimeline(tester, (
      series: seriesOf([ingestion('Alpha', 0)]),
      now: at(10),
      notes: [note(30, 'Hidden', shown: false)],
    ));
    expect(find.textContaining('Hidden'), findsNothing);

    await pumpTimeline(tester, (series: const [], now: at(0), notes: const []));
    expect(find.text('Nothing to show on the timeline yet.'), findsOneWidget);
  });

  testWidgets('each curve has the color of its substance, with its number', (
    tester,
  ) async {
    TimelineStyle style() => painterOf(tester).scene.style;
    final people = scenarios()['people']!;
    await pumpTimeline(tester, people, brightness: Brightness.light);
    Color line(SubstanceColor color) => Color(color.strokeOnLightArgb);
    // Alpha, Beta, and Alpha again for Alex and for Sam.
    expect(style().seriesColors, [
      line(SubstanceColor.gold),
      line(SubstanceColor.pink),
      line(SubstanceColor.lightGold),
      line(SubstanceColor.darkGold),
    ]);
    const scheme = AppTheme.lightScheme;
    expect(style().now, scheme.onSurface);

    // Another stored color rebuilds the scene.
    await pumpTimeline(
      tester,
      people,
      brightness: Brightness.light,
      colors: {'Alpha': SubstanceColor.blue.argb},
    );
    expect(style().seriesColors, [
      line(SubstanceColor.blue),
      scheme.onSurfaceVariant,
      line(SubstanceColor.lightBlue),
      line(SubstanceColor.darkBlue),
    ]);
  });

  testWidgets('a note is marked in its color, and without one in grey', (
    tester,
  ) async {
    final scenario = (
      series: seriesOf([ingestion('Alpha', 0)]),
      now: at(100),
      notes: [
        note(30, 'Music', color: SubstanceColor.teal.argb),
        note(60, 'Water', color: TimedNote.noColorArgb),
      ],
    );
    for (final (brightness, scheme) in [
      (Brightness.light, AppTheme.lightScheme),
      (Brightness.dark, AppTheme.darkScheme),
    ]) {
      await pumpTimeline(tester, scenario, brightness: brightness);
      final colors = [
        substanceStrokeOn(scheme, SubstanceColor.teal.argb),
        scheme.onSurfaceVariant,
      ];
      expect([
        for (final (_, color) in painterOf(tester).scene.notes) color,
      ], colors);
      // The same flag stands next to the text of each.
      expect(
        tester.widgetList<Icon>(find.byIcon(Icons.flag)).map((i) => i.color),
        colors,
      );
    }
  });

  testWidgets('now outside the timeline is said, not drawn', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpTimeline(tester, (
      series: seriesOf([ingestion('Alpha', 0)]),
      now: at(3000),
      notes: const [],
    ));
    expect(plotNode(tester).label, contains('Now is outside this timeline.'));
    handle.dispose();
  });

  testWidgets('a new now updates the summary', (tester) async {
    final handle = tester.ensureSemantics();
    final key = GlobalKey();
    final series = seriesOf([ingestion('Alpha', 0)]);
    await pumpTimeline(tester, (
      series: series,
      now: at(100),
      notes: const [],
    ), key: key);
    await pumpTimeline(tester, (
      series: series,
      now: at(130),
      notes: const [],
    ), key: key);
    expect(plotNode(tester).label, contains('Now: 11:10 PM.'));
    handle.dispose();
  });

  testWidgets('a window over several days labels times with the date', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await pumpTimeline(tester, (
      series: seriesOf([ingestion('Alpha', 0), ingestion('Delta', 1500)]),
      now: at(0),
      notes: const [],
    ));
    expect(plotNode(tester).label, contains('Dec 1, 9:00 PM'));
    handle.dispose();
  });

  for (final scale in [1.0, 2.0]) {
    testWidgets('no overflow at ${scale * 100} % text', (tester) async {
      for (final scenario in scenarios().values) {
        await pumpTimeline(tester, scenario, textScale: scale);
        expect(tester.takeException(), isNull);
        expect(find.byType(ExperienceTimeline), findsOneWidget);
      }
    });
  }

  test('the zone database is loaded', () {
    expect(tz.getLocation('Europe/Madrid').name, 'Europe/Madrid');
  });
}
