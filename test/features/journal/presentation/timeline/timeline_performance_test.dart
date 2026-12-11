// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:zadrya/features/journal/domain/timeline/timeline_series.dart';
import 'package:zadrya/features/journal/presentation/timeline/timeline_painter.dart';
import 'package:zadrya/features/journal/presentation/timeline/timeline_scene.dart';

import 'timeline_scenarios.dart';

/// A benchmark-style check of docs/adr/0031-timeline-painter.md
/// (Performance), by counts rather than wall-clock time: dragging across a
/// busy timeline repaints the cursor at every move, never the curves, and
/// rebuilds no scene.
void main() {
  setUpAll(tz_data.initializeTimeZones);

  testWidgets('a drag never repaints the curves', (tester) async {
    // Eight series of three ingestions each, with time ranges and planned
    // redoses: more than an experience usually holds.
    final names = ['Alpha', 'Beta', 'Gamma', 'Delta'];
    final ingestions = [
      for (var s = 0; s < 8; s++)
        for (var i = 0; i < 3; i++)
          ingestion(
            '${names[s % 4]}$s',
            s * 20 + i * 90,
            end: i == 1 ? s * 20 + i * 90 + 30 : null,
            planned: i == 2,
          ),
    ];
    // 'Alpha3' uses the entry of 'Alpha'; 'Delta' has none.
    final series = buildTimelineSeries(
      ingestions,
      (substance, route) => roas[substance.replaceAll(RegExp('[0-9]'), '')],
    );
    await pumpTimeline(tester, (series: series, now: at(150), notes: const []));

    final painters = tester
        .widgetList<CustomPaint>(find.byType(CustomPaint))
        .map((w) => w.painter)
        .whereType<TimelinePainter>()
        .toList();
    expect(painters, hasLength(1));
    final scene = painters.single.scene;
    final paintsBefore = TimelinePainter.debugPaintCount;
    final buildsBefore = TimelineScene.debugBuildCount;
    final cursorPaintsBefore = TimelineCursorPainter.debugPaintCount;

    final plot = tester.getRect(find.byType(GestureDetector).last);
    final gesture = await tester.startGesture(
      plot.centerLeft + const Offset(20, 0),
    );
    for (var i = 0; i < 120; i++) {
      await gesture.moveBy(Offset(plot.width / 150, 0));
      await tester.pump();
    }
    await gesture.up();
    await tester.pump();
    expect(find.textContaining('Reading at'), findsOneWidget);

    expect(
      TimelinePainter.debugPaintCount,
      paintsBefore,
      reason: 'the curves are in their own RepaintBoundary',
    );
    final after = tester
        .widgetList<CustomPaint>(find.byType(CustomPaint))
        .map((w) => w.painter)
        .whereType<TimelinePainter>()
        .single;
    expect(identical(after.scene, scene), isTrue, reason: 'no scene rebuilt');
    expect(TimelineScene.debugBuildCount, buildsBefore);
    expect(
      TimelineCursorPainter.debugPaintCount - cursorPaintsBefore,
      greaterThanOrEqualTo(100),
      reason: 'the cursor follows every move',
    );
  });
}
