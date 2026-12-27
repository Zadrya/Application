// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter/semantics.dart' show SemanticsBinding, SemanticsService;
import 'package:material_ui/material_ui.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:zadrya/core/domain/substance_colors.dart';
import 'package:zadrya/core/theme/figure_styles.dart';
import 'package:zadrya/core/widgets/substance_dot.dart';
import 'package:zadrya/features/journal/domain/models/timed_note.dart';
import 'package:zadrya/features/journal/domain/timeline/timeline_layout.dart';
import 'package:zadrya/features/journal/domain/timeline/timeline_series.dart';
import 'package:zadrya/features/journal/domain/timeline/timeline_ticks.dart';
import 'package:zadrya/features/journal/presentation/timeline/timeline_format.dart';
import 'package:zadrya/features/journal/presentation/timeline/timeline_painter.dart';
import 'package:zadrya/features/journal/presentation/timeline/timeline_scene.dart';
import 'package:zadrya/features/substances/domain/curve/intensity_curve.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

/// The timeline of an experience: a curve per person, substance and route,
/// the now line, clock or relative time, uncertainty shading, infusions, a
/// dashed planned redose, markers with the reason when a curve is missing,
/// timed notes, and a drag readout (docs/SPEC.md, Timeline;
/// docs/adr/0031-timeline-painter.md).
///
/// It is fed plain inputs: build [series] once with [buildTimelineSeries]
/// when the ingestions or the dataset change, and pass the same list until
/// then.
class ExperienceTimeline extends StatefulWidget {
  /// Creates the timeline.
  const new({
    required this.series,
    required this.now,
    required this.zone,
    this.notes = const [],
    this.colors = const {},
    this.nameOf,
    this.consumerNameOf,
    this.initialMode = TimelineTimeMode.clock,
    this.onModeChanged,
    this.plotHeight = 180,
    super.key,
  });

  /// The curves, from [buildTimelineSeries].
  final List<TimelineSeries> series;

  /// The current time.
  final DateTime now;

  /// The zone of clock times: the experience's.
  final tz.Location zone;

  /// The experience's timed notes; those not shown on the timeline are left
  /// out.
  final List<TimedNote> notes;

  /// The stored colors of the substances, by reference
  /// (docs/adr/0066-substance-colors.md, Lines).
  final Map<String, int> colors;

  /// The name shown for a substance reference (a custom substance's id, for
  /// example); the reference itself by default.
  final String Function(String substanceRef)? nameOf;

  /// The spelling a companion is shown with (docs/adr/0038-consumer-names.md);
  /// the one of the series by default.
  final String Function(String consumerName)? consumerNameOf;

  /// The time mode shown until the user picks the other one.
  final TimelineTimeMode initialMode;

  /// Told the time mode the user picks.
  final ValueChanged<TimelineTimeMode>? onModeChanged;

  /// The height of the plot, without its labels.
  final double plotHeight;

  @override
  State<ExperienceTimeline> createState() => _ExperienceTimelineState();
}

class _ExperienceTimelineState extends State<ExperienceTimeline> {
  late TimelineTimeMode _mode = widget.initialMode;
  final _cursor = ValueNotifier<DateTime?>(null);
  TimelineWindow? _window;
  double _top = 1;
  late DateTime _origin;
  List<TimedNote> _notes = const [];
  int _layoutVersion = 0;
  TimelineScene? _scene;
  Object? _sceneKey;

  /// The step of the adjust actions.
  static const _step = Duration(minutes: 15);

  @override
  void initState() {
    super.initState();
    SemanticsBinding.instance.addSemanticsEnabledListener(_semanticsChanged);
    _layout();
  }

  @override
  void didUpdateWidget(ExperienceTimeline oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialMode != widget.initialMode) _mode = widget.initialMode;
    if (!identical(oldWidget.series, widget.series) ||
        oldWidget.now != widget.now ||
        oldWidget.zone != widget.zone ||
        !identical(oldWidget.notes, widget.notes)) {
      _layout();
    }
  }

  @override
  void dispose() {
    SemanticsBinding.instance.removeSemanticsEnabledListener(_semanticsChanged);
    _cursor.dispose();
    super.dispose();
  }

  void _semanticsChanged() {
    if (mounted) setState(() {});
  }

  void _layout() {
    _notes = [
      for (final note in widget.notes)
        if (note.showInTimeline) note,
    ]..sort((a, b) => a.at.compareTo(b.at));
    _window = timelineWindow(
      widget.series,
      now: widget.now,
      notes: [for (final note in _notes) note.at],
    );
    _top = timelineTop(widget.series);
    final starts = [for (final s in widget.series) s.firstStart];
    _origin = starts.isEmpty
        ? (_window?.start ?? widget.now)
        : starts.reduce((a, b) => a.isBefore(b) ? a : b);
    final at = _cursor.value;
    if (at != null && !(_window?.contains(at) ?? false)) _cursor.value = null;
    _layoutVersion++;
  }

  String _name(int index) {
    final l10n = AppLocalizations.of(context);
    final series = widget.series[index];
    final substance =
        widget.nameOf?.call(series.substanceRef) ?? series.substanceRef;
    final route = l10n.routeName(series.route.name);
    final consumer = series.consumerName;
    if (consumer == null) {
      // With a companion's curve next to it, the user's own says so too.
      return widget.series.any((s) => s.consumerName != null)
          ? l10n.timelineSeriesNameMine(index + 1, substance, route)
          : l10n.timelineSeriesName(index + 1, substance, route);
    }
    return l10n.timelineSeriesNameOfCompanion(
      index + 1,
      substance,
      route,
      widget.consumerNameOf?.call(consumer) ?? consumer,
    );
  }

  /// [at] to the whole minute, inside the window.
  DateTime _snapped(DateTime at) {
    final window = _window!;
    final snapped = DateTime.fromMillisecondsSinceEpoch(
      (at.millisecondsSinceEpoch / Duration.millisecondsPerMinute).round() *
          Duration.millisecondsPerMinute,
      isUtc: true,
    );
    if (snapped.isBefore(window.start)) return window.start;
    if (snapped.isAfter(window.end)) return window.end;
    return snapped;
  }

  void _moveTo(DateTime at) => _cursor.value = _snapped(at);

  /// Where the adjust actions move the reading: [by] from the reading, or
  /// from now (or the start) before any.
  DateTime _adjusted(Duration by) {
    final window = _window!;
    final base =
        _cursor.value ??
        (window.contains(widget.now) ? widget.now : window.start);
    return _snapped(base.add(by));
  }

  TimelineScene _sceneFor(
    Size size,
    TimelineFormat format,
    TimelineStyle style,
    TextScaler scaler,
    TextDirection direction,
  ) {
    final key = (
      size,
      _mode,
      style,
      scaler,
      direction,
      format.locale,
      widget.zone.name,
      _layoutVersion,
    );
    if (_scene != null && _sceneKey == key) return _scene!;
    final window = _window!;
    final scheme = Theme.of(context).colorScheme;
    final ticks = _ticks(size, window, format, style, scaler, direction);
    _sceneKey = key;
    return _scene = TimelineScene.build(
      size: size,
      series: widget.series,
      window: window,
      top: _top,
      ticks: ticks,
      now: widget.now,
      nowLabel: format.l10n.timelineNow,
      notes: [for (final note in _notes) (note.at, noteColorOn(scheme, note))],
      style: style,
      textScaler: scaler,
      textDirection: direction,
    );
  }

  /// The ticks of the smallest step whose labels fit in the smallest gap
  /// between two ticks on the scene's plot, at this size and text size
  /// (docs/adr/0031-timeline-painter.md, Axis).
  List<(DateTime, String)> _ticks(
    Size size,
    TimelineWindow window,
    TimelineFormat format,
    TimelineStyle style,
    TextScaler scaler,
    TextDirection direction,
  ) {
    final plotWidth = TimelineScene.plotRectFor(
      size: size,
      style: style,
      textScaler: scaler,
    ).width;
    for (final step in tickSteps) {
      final result = timelineTicks(
        window,
        mode: _mode,
        zone: widget.zone,
        origin: _origin,
        step: step,
      );
      final labels = [
        for (final tick in result.ticks) format.tick(tick, result.step),
      ];
      var widest = 0.0;
      for (final label in labels) {
        final painter = TextPainter(
          text: TextSpan(text: label, style: style.label),
          textDirection: direction,
          textScaler: scaler,
          maxLines: 1,
        )..layout();
        if (painter.width > widest) widest = painter.width;
        painter.dispose();
      }
      final gap = result.smallestGap;
      if (step == tickSteps.last ||
          gap == null ||
          widest + 8 <=
              gap.inMicroseconds /
                  Duration.microsecondsPerMinute /
                  window.minutes *
                  plotWidth) {
        return [
          for (final (i, tick) in result.ticks.indexed) (tick.at, labels[i]),
        ];
      }
    }
    return const [];
  }

  /// The readout of every series at [at], one entry per series: its name
  /// and its lines.
  List<(String, List<String>)> _readout(DateTime at, TimelineFormat format) {
    final l10n = format.l10n;
    // A flagged reading never shows an equivalent dose of zero: the flag
    // says how long effects can last instead.
    List<String> values(CurveValue v) {
      final dose = v.equivalentDose;
      final flag = v.undrawnUntil == null
          ? null
          : v.isEndKnown
          ? l10n.timelineBeyondCurve(format.instant(v.undrawnUntil!))
          : l10n.timelineBeyondCurveAtLeast(format.instant(v.undrawnUntil!));
      return [
        l10n.timelineReadingValue(
          format.percent(v.percentOfPeak),
          format.percent(v.lowestPercent),
          format.percent(v.highestPercent),
        ),
        if (dose == null)
          l10n.timelineEquivalentDoseUnknown
        else if (flag == null || dose > 0)
          l10n.timelineEquivalentDose(format.dose(dose, v.units)),
        ?flag,
      ];
    }

    return [
      for (final (index, series) in widget.series.indexed)
        (
          _name(index),
          () {
            final reading = readSeries(series, at);
            if (reading.missing case final reason?) {
              return [l10n.timelineNoCurve(reason.name)];
            }
            final actual = reading.actual;
            final planned = reading.planned;
            return [
              if (actual != null) ...values(actual),
              if (actual == null && planned == null) l10n.timelineNotTakenYet,
              if (planned != null)
                l10n.timelineWithPlanned(values(planned).join('; ')),
            ];
          }(),
        ),
    ];
  }

  String _readoutText(DateTime at, TimelineFormat format) => [
    format.l10n.timelineReadoutAt(format.instant(at)),
    for (final (name, lines) in _readout(at, format)) ...[name, ...lines],
  ].join('\n');

  String _summary(TimelineFormat format) {
    final l10n = format.l10n;
    final window = _window!;
    final parts = [
      l10n.timelineSummarySpan(
        format.instant(window.start),
        format.instant(window.end),
      ),
    ];
    for (final (index, series) in widget.series.indexed) {
      final name = _name(index);
      if (series.missingReason case final reason?) {
        parts
          ..add(
            l10n.timelineSummaryMissing(
              name,
              series.ingestions
                  .map((i) => format.instant(i.startAt))
                  .join(', '),
            ),
          )
          ..add(l10n.timelineNoCurve(reason.name));
        continue;
      }
      if (series.actual case final IntensityCurve curve) {
        final peak = curvePeak(curve);
        final peakText = peak.from == peak.to
            ? format.instant(peak.from)
            : l10n.timelineTimeSpan(
                format.instant(peak.from),
                format.instant(peak.to),
              );
        final end = format.instant(curve.effectsEndAt);
        parts.add(
          curve.isEndKnown
              ? l10n.timelineSummaryCurve(name, peakText, end)
              : l10n.timelineSummaryCurveAtLeast(name, peakText, end),
        );
        if (curve.isApproximate) {
          parts.add(l10n.timelineSummaryApproximate(name));
        }
      }
      if (series.withPlanned ?? series.actual case final IntensityCurve all) {
        // A planned dose's end is named apart, never like a real one's.
        DateTime? latest(bool planned) =>
            undrawnSpans(all)
                .where((span) => span.planned == planned)
                .map((span) => span.to)
                .fold(null, (a, b) => a == null || b.isAfter(a) ? b : a);
        // Without a known end the summary of the curve says all of this.
        if (latest(false) case final end? when all.isEndKnown) {
          parts.add(l10n.timelineSummaryUndrawn(name, format.instant(end)));
        }
        if (latest(true) case final end?) {
          final text = all.isEndKnown
              ? l10n.timelineSummaryUndrawnPlanned
              : l10n.timelineSummaryUndrawnPlannedAtLeast;
          parts.add(text(name, format.instant(end)));
        }
      }
      for (final ingestion in series.ingestions) {
        if (ingestion.isPlanned) {
          parts.add(
            l10n.timelineSummaryPlanned(
              name,
              format.instant(ingestion.startAt),
            ),
          );
        }
      }
    }
    parts.add(
      window.contains(widget.now)
          ? l10n.timelineSummaryNow(format.instant(widget.now))
          : l10n.timelineSummaryNowOutside,
    );
    for (final note in _notes) {
      parts.add(l10n.timelineNote(format.instant(note.at), note.text));
    }
    return parts.join(' ');
  }

  void _announce(TimelineFormat format) {
    final at = _cursor.value;
    if (at == null) return;
    unawaited(
      SemanticsService.sendAnnouncement(
        View.of(context),
        _readoutText(at, format),
        Directionality.of(context),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final window = _window;
    if (window == null) return Text(l10n.timelineEmpty);
    final theme = Theme.of(context);
    final format = TimelineFormat.of(
      context,
      mode: _mode,
      zone: widget.zone,
      origin: _origin,
      window: window,
    );
    final style = TimelineStyle.of(
      context,
      seriesArgbs: SubstanceColor.ofCurves([
        for (final series in widget.series) series.substanceRef,
      ], widget.colors),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        SegmentedButton<TimelineTimeMode>(
          segments: [
            ButtonSegment(
              value: TimelineTimeMode.clock,
              label: Text(l10n.timelineModeClock),
            ),
            ButtonSegment(
              value: TimelineTimeMode.relative,
              label: Text(l10n.timelineModeRelative),
            ),
          ],
          selected: {_mode},
          showSelectedIcon: false,
          onSelectionChanged: (selection) {
            setState(() => _mode = selection.single);
            widget.onModeChanged?.call(_mode);
          },
        ),
        const SizedBox(height: 8),
        LayoutBuilder(
          builder: (context, constraints) {
            final scaler = MediaQuery.textScalerOf(context);
            final strips = TimelineScene.stripHeights(
              style: style,
              textScaler: scaler,
            );
            final badge = TimelineScene.badgeRadiusFor(
              style: style,
              textScaler: scaler,
            );
            final height =
                strips.top + badge * 2 + 4 + widget.plotHeight + strips.bottom;
            final scene = _sceneFor(
              Size(constraints.maxWidth, height),
              format,
              style,
              scaler,
              Directionality.of(context),
            );
            final chart = GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (d) => _moveTo(scene.instantAt(d.localPosition.dx)),
              onHorizontalDragStart: (d) =>
                  _moveTo(scene.instantAt(d.localPosition.dx)),
              onHorizontalDragUpdate: (d) =>
                  _moveTo(scene.instantAt(d.localPosition.dx)),
              onHorizontalDragEnd: (_) => _announce(format),
              child: SizedBox(
                width: constraints.maxWidth,
                height: height,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    RepaintBoundary(
                      child: CustomPaint(painter: TimelinePainter(scene)),
                    ),
                    RepaintBoundary(
                      child: CustomPaint(
                        painter: TimelineCursorPainter(scene, _cursor),
                      ),
                    ),
                  ],
                ),
              ),
            );
            final summary = _summary(format);
            return ValueListenableBuilder(
              valueListenable: _cursor,
              child: chart,
              builder: (context, at, child) {
                // The readouts are built only while an assistive technology
                // reads the tree, never on a plain drag.
                final read =
                    at != null && SemanticsBinding.instance.semanticsEnabled;
                return Semantics(
                  container: true,
                  label: summary,
                  value: read ? _readoutText(at, format) : null,
                  increasedValue: read
                      ? _readoutText(_adjusted(_step), format)
                      : null,
                  decreasedValue: read
                      ? _readoutText(_adjusted(-_step), format)
                      : null,
                  hint: l10n.timelineAdjustHint,
                  onIncrease: () => _cursor.value = _adjusted(_step),
                  onDecrease: () => _cursor.value = _adjusted(-_step),
                  child: ExcludeSemantics(child: child),
                );
              },
            );
          },
        ),
        const SizedBox(height: 8),
        // Below the plot, so that its height can change during a drag
        // without moving the plot under the finger.
        ExcludeSemantics(
          child: ValueListenableBuilder(
            valueListenable: _cursor,
            builder: (context, at, _) => _Readout(
              heading: at == null
                  ? l10n.timelineDragHint
                  : l10n.timelineReadoutAt(format.instant(at)),
              entries: at == null ? const [] : _readout(at, format),
            ),
          ),
        ),
        const SizedBox(height: 12),
        for (final (index, series) in widget.series.indexed)
          _LegendEntry(
            index: index,
            name: _name(index),
            series: series,
            style: style,
          ),
        const SizedBox(height: 4),
        Text(
          l10n.timelineShadingLegend,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        for (final note in _notes)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.flag,
                  size: 16,
                  color: noteColorOn(theme.colorScheme, note),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    l10n.timelineNote(format.instant(note.at), note.text),
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// The color of the marker of [note], at least 3:1 on the surface of [scheme];
/// the one of secondary text when nobody chose a color
/// (docs/adr/0031-timeline-painter.md, Drawing).
Color noteColorOn(ColorScheme scheme, TimedNote note) => note.hasColor
    ? substanceStrokeOn(scheme, note.colorArgb)
    : scheme.onSurfaceVariant;

/// The readout below the plot: a heading, then each series with its lines,
/// in tabular figures.
class _Readout extends StatelessWidget {
  const new({required this.heading, required this.entries});

  final String heading;
  final List<(String, List<String>)> entries;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final figures = FigureStyles.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(heading, style: FigureStyles.tabular(theme.textTheme.titleSmall)),
        for (final (name, lines) in entries) ...[
          const SizedBox(height: 4),
          Text(name, style: theme.textTheme.labelLarge),
          for (final line in lines) Text(line, style: figures.time),
        ],
      ],
    );
  }
}

/// A series in the legend: its badge, a sample of its stroke, its name and
/// what is special about it.
class _LegendEntry extends StatelessWidget {
  const new({
    required this.index,
    required this.name,
    required this.series,
    required this.style,
  });

  final int index;
  final String name;
  final TimelineSeries series;
  final TimelineStyle style;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final actual = series.actual;
    final notes = [
      if (series.missingReason case final reason?)
        l10n.timelineNoCurve(reason.name),
      if (actual is IntensityCurve && actual.isApproximate)
        l10n.timelineApproximate,
      if (series.withPlanned != null) l10n.timelinePlannedLegend,
      if (series.withPlanned ?? actual case final IntensityCurve curve)
        for (final planned in [false, true])
          if (undrawnSpans(curve).any((span) => span.planned == planned))
            switch ((planned, curve.isEndKnown)) {
              (false, true) => l10n.timelineUndrawnLegend,
              (false, false) => l10n.timelineUndrawnLegendAtLeast,
              (true, true) => l10n.timelineUndrawnPlannedLegend,
              (true, false) => l10n.timelineUndrawnPlannedLegendAtLeast,
            },
    ];
    final pattern = series.missingReason != null
        ? _Pattern.marker
        : actual == null
        ? _Pattern.dashed
        : actual is IntensityCurve && actual.isApproximate
        ? _Pattern.dotted
        : _Pattern.solid;
    final scaler = MediaQuery.textScalerOf(context);
    final radius = TimelineScene.badgeRadiusFor(
      style: style,
      textScaler: scaler,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ExcludeSemantics(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: radius * 2,
                  height: radius * 2,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: style.colorOf(index),
                    shape: BoxShape.circle,
                  ),
                  child: Text(
                    '${index + 1}',
                    textScaler: TextScaler.noScaling,
                    style: style.badge.copyWith(
                      color: style.onColorOf(index),
                      fontSize: scaler.scale(style.badge.fontSize ?? 11),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                CustomPaint(
                  size: const Size(28, 16),
                  painter: _SamplePainter(style.colorOf(index), pattern),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name, style: theme.textTheme.bodyMedium),
                for (final note in notes)
                  Text(
                    note,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

enum _Pattern { solid, dotted, dashed, marker }

class _SamplePainter extends CustomPainter {
  new(this.color, this.pattern);

  final Color color;
  final _Pattern pattern;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2.5
      ..style = PaintingStyle.stroke;
    final y = size.height / 2;
    switch (pattern) {
      case _Pattern.solid:
        canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
      case _Pattern.dotted || _Pattern.dashed:
        final (on, off) = pattern == _Pattern.dotted ? (2.0, 4.0) : (8.0, 5.0);
        for (var x = 0.0; x < size.width; x += on + off) {
          canvas.drawLine(
            Offset(x, y),
            Offset((x + on).clamp(0, size.width), y),
            paint,
          );
        }
      case _Pattern.marker:
        final c = size.center(Offset.zero);
        canvas.drawPath(
          Path()
            ..moveTo(c.dx, c.dy - 7)
            ..lineTo(c.dx + 6, c.dy)
            ..lineTo(c.dx, c.dy + 7)
            ..lineTo(c.dx - 6, c.dy)
            ..close(),
          paint..strokeWidth = 1.5,
        );
    }
  }

  @override
  bool shouldRepaint(_SamplePainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.pattern != pattern;
}
