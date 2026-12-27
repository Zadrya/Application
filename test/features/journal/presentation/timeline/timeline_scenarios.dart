// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:zadrya/app.dart';
import 'package:zadrya/core/theme/app_theme.dart';
import 'package:zadrya/features/dataset/domain/models/substance_dataset.dart';
import 'package:zadrya/features/journal/domain/models/ingestion.dart';
import 'package:zadrya/features/journal/domain/models/ingestion_route.dart';
import 'package:zadrya/features/journal/domain/models/timed_note.dart';
import 'package:zadrya/features/journal/domain/timeline/timeline_series.dart';
import 'package:zadrya/features/journal/presentation/timeline/experience_timeline.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

/// Minute zero of every scenario: 21:00 in Madrid.
final origin = DateTime.utc(2026, 12, 1, 20);

/// [minutes] after [origin].
DateTime at(num minutes) =>
    origin.add(Duration(milliseconds: (minutes * 60000).round()));

const Map<String, Object> _dose = {
  'units': 'mg',
  'thresholdMin': 10,
  'lightMin': 20,
  'commonMin': 50,
  'strongMin': 150,
  'heavyMin': 500,
};

/// The routes of test/fixtures/journal/timeline.json: 'Alpha' has every
/// phase, 'Beta' shorter phases, 'Gamma' a total that its phases outlast
/// (approximate, the end not known), 'Epsilon' every phase and a longer
/// total, and anything else no entry.
final Map<String, Roa> roas = {
  'Alpha': Roa.fromJson(const {
    'route': 'oral',
    'dose': _dose,
    'duration': {
      'onset': {'min': 20, 'max': 40},
      'comeup': {'min': 20, 'max': 40},
      'peak': {'min': 60, 'max': 120},
      'offset': {'min': 60, 'max': 120},
      'total': {'min': 180, 'max': 300},
    },
  }),
  'Beta': Roa.fromJson(const {
    'route': 'oral',
    'dose': _dose,
    'duration': {
      'onset': {'min': 10, 'max': 20},
      'comeup': {'min': 10, 'max': 20},
      'peak': {'min': 30, 'max': 60},
      'offset': {'min': 30, 'max': 90},
    },
  }),
  'Gamma': Roa.fromJson(const {
    'route': 'oral',
    'dose': _dose,
    'duration': {
      'onset': {'min': 30, 'max': 60},
      'peak': {'min': 600, 'max': 900},
      'total': {'min': 240, 'max': 360},
    },
  }),
  'Epsilon': Roa.fromJson(const {
    'route': 'oral',
    'dose': _dose,
    'duration': {
      'onset': {'min': 20, 'max': 40},
      'comeup': {'min': 20, 'max': 40},
      'peak': {'min': 60, 'max': 120},
      'offset': {'min': 60, 'max': 120},
      'total': {'min': 180, 'max': 960},
    },
  }),
};

var _ids = 0;

/// An ingestion of [substance] at [start] minutes.
Ingestion ingestion(
  String substance,
  num start, {
  num? end,
  double? dose = 100,
  bool planned = false,
  String? consumer,
}) => Ingestion(
  id: '019ad2a0-0000-7000-8000-${(++_ids).toString().padLeft(12, '0')}',
  experienceId: '019ad2a0-0000-7000-8000-0000000000e1',
  substanceRef: substance,
  route: const DatasetRoute(AdministrationRoute.oral),
  dose: dose,
  units: 'mg',
  startAt: at(start),
  endAt: end == null ? null : at(end),
  zoneId: 'Europe/Madrid',
  isPlanned: planned,
  consumerName: consumer,
);

/// A timed note at [minutes].
TimedNote note(
  num minutes,
  String text, {
  bool shown = true,
  int color = 0xFF4C7DFF,
}) => TimedNote(
  id: '019ad2a0-0000-7000-8000-${(++_ids).toString().padLeft(12, '0')}',
  experienceId: '019ad2a0-0000-7000-8000-0000000000e1',
  at: at(minutes),
  text: text,
  colorArgb: color,
  showInTimeline: shown,
);

/// The series of [ingestions] over [roas].
List<TimelineSeries> seriesOf(List<Ingestion> ingestions) =>
    buildTimelineSeries(ingestions, (substance, route) => roas[substance]);

/// One golden or widget scenario.
typedef Scenario = ({
  List<TimelineSeries> series,
  DateTime now,
  List<TimedNote> notes,
});

/// The scenarios of the goldens.
Map<String, Scenario> scenarios() => {
  'single': (
    series: seriesOf([ingestion('Alpha', 0)]),
    now: at(100),
    notes: const [],
  ),
  'redose': (
    series: seriesOf([
      ingestion('Alpha', 0),
      ingestion('Beta', 60, dose: 50),
      ingestion('Alpha', 150, planned: true),
    ]),
    now: at(120),
    notes: [note(90, 'Warm and talkative')],
  ),
  'people': (
    series: seriesOf([
      ingestion('Alpha', 0),
      ingestion('Alpha', 20, dose: 60, consumer: 'Alex'),
      ingestion('Alpha', 60, dose: 80, consumer: 'Sam'),
      ingestion('Beta', 90),
    ]),
    now: at(110),
    notes: const [],
  ),
  'infusion': (
    series: seriesOf([ingestion('Alpha', 0, end: 60)]),
    now: at(200),
    notes: const [],
  ),
  'missing': (
    series: seriesOf([
      ingestion('Gamma', 0),
      ingestion('Delta', 30, dose: null),
      ingestion('Gamma', 240, planned: true),
    ]),
    now: at(60),
    notes: const [],
  ),
};

/// The stored colors of the substances of the scenarios.
const substanceColors = {
  'Alpha': 0xFEEBAA1F,
  'Beta': 0xFEEE7BB5,
  'Gamma': 0xFE77A6FF,
  'Delta': 0xFEBF8CF5,
  'Epsilon': 0xFE0EBFC0,
};

/// The box around the timeline, on the theme's surface.
const timelineBox = Key('timeline-box');

/// Pumps [scenario] alone in the app's theme and language, scrollable.
Future<void> pumpTimeline(
  WidgetTester tester,
  Scenario scenario, {
  Locale locale = const Locale('en'),
  Brightness brightness = Brightness.dark,
  double textScale = 1,
  Key? key,
  String zone = 'Europe/Madrid',
  String Function(String name)? consumerNameOf,
  Map<String, int> colors = substanceColors,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: brightness == Brightness.dark ? AppTheme.dark : AppTheme.light,
      locale: locale,
      localizationsDelegates: ZadryaApp.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: Scaffold(
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Builder(
            // The theme's surface behind the timeline, so that its golden
            // shows the colors it is drawn on.
            builder: (context) => ColoredBox(
              key: timelineBox,
              color: Theme.of(context).colorScheme.surface,
              child: ExperienceTimeline(
                key: key,
                series: scenario.series,
                now: scenario.now,
                zone: tz.getLocation(zone),
                notes: scenario.notes,
                colors: colors,
                consumerNameOf: consumerNameOf,
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}
