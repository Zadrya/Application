// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:zadrya/features/journal/domain/timeline/timeline_layout.dart';
import 'package:zadrya/features/journal/domain/timeline/timeline_ticks.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

/// The shortest window whose clock times carry the date: a shorter one can
/// cross midnight, but its times cannot be read on the wrong day.
const datedWindow = Duration(hours: 12);

/// Formats the times, percentages and doses of the timeline in the current
/// language, in clock or relative time (docs/adr/0031-timeline-painter.md).
@immutable
class TimelineFormat {
  /// Creates the formatter.
  new({
    required this.l10n,
    required this.locale,
    required this.mode,
    required this.zone,
    required this.origin,
    required TimelineWindow window,
  }) : _withDates = window.end.difference(window.start) >= datedWindow;

  /// The formatter of [context].
  factory of(
    BuildContext context, {
    required TimelineTimeMode mode,
    required tz.Location zone,
    required DateTime origin,
    required TimelineWindow window,
  }) => TimelineFormat(
    l10n: AppLocalizations.of(context),
    locale: Localizations.localeOf(context).toLanguageTag(),
    mode: mode,
    zone: zone,
    origin: origin,
    window: window,
  );

  /// The messages.
  final AppLocalizations l10n;

  /// The language tag.
  final String locale;

  /// Clock or relative time.
  final TimelineTimeMode mode;

  /// The zone of clock times.
  final tz.Location zone;

  /// Zero of relative time: the first ingestion.
  final DateTime origin;

  /// Whether clock times carry the date: the window lasts [datedWindow] or
  /// more, so a time could be read on the wrong day.
  final bool _withDates;

  /// The label of [tick], [step] minutes from the next one: in clock time,
  /// the date at midnight and for steps of a day, and the UTC offset in an
  /// hour a daylight saving change repeats.
  String tick(TimelineTick tick, int step) {
    if (mode == TimelineTimeMode.relative) return relative(tick.sinceOrigin);
    final label =
        step >= Duration.minutesPerDay ||
            (tick.local.hour == 0 && tick.local.minute == 0)
        ? DateFormat.MMMd(locale).format(tick.local)
        : DateFormat.jm(locale).format(tick.local);
    return tick.repeated
        ? l10n.timelineTimeWithOffset(
            label,
            utcOffset(tick.local.timeZoneOffset),
          )
        : label;
  }

  /// [offset] from UTC, such as "UTC+2" or "UTC-3:30".
  String utcOffset(Duration offset) {
    final minutes = offset.inMinutes.abs();
    final hours = minutes ~/ 60;
    final rest = minutes % 60;
    final sign = offset.isNegative ? '-' : '+';
    return l10n.timelineUtcOffset(
      rest == 0
          ? '$sign$hours'
          : '$sign$hours:${rest.toString().padLeft(2, '0')}',
    );
  }

  /// [at] in the current mode.
  String instant(DateTime at) => switch (mode) {
    TimelineTimeMode.relative => relative(at.difference(origin)),
    TimelineTimeMode.clock => clock(at),
  };

  /// [at] on the clock of the zone, with the date in a window of
  /// [datedWindow] or more.
  String clock(DateTime at) {
    final local = tz.TZDateTime.from(at, zone);
    final time = DateFormat.jm(locale).format(local);
    return _withDates
        ? l10n.timelineDateTime(DateFormat.MMMd(locale).format(local), time)
        : time;
  }

  /// [offset] from the first ingestion, with its sign.
  String relative(Duration offset) {
    final minutes = _wholeMinutes(offset);
    if (minutes == 0) return duration(Duration.zero);
    final text = duration(Duration(minutes: minutes.abs()));
    return minutes > 0
        ? l10n.timelineAfterStart(text)
        : l10n.timelineBeforeStart(text);
  }

  /// [value] as hours and minutes.
  String duration(Duration value) {
    final total = _wholeMinutes(value).abs();
    final hours = total ~/ 60;
    final minutes = total % 60;
    if (hours == 0) return l10n.timelineMinutes(minutes);
    if (minutes == 0) return l10n.timelineHours(hours);
    return l10n.timelineHoursMinutes(hours, minutes);
  }

  /// [value] as a whole percentage, "<1 %" when above zero but below half
  /// a percent, so that a curve that has not ended never reads 0 %.
  String percent(double value) {
    if (value > 0 && value < 0.5) return l10n.timelinePercentBelowOne;
    return l10n.timelinePercent(
      NumberFormat.decimalPattern(locale).format(value.round()),
    );
  }

  /// [amount] in [units]: one decimal at most from one unit up, and two
  /// significant digits below, so that a small dose never reads 0.
  String dose(double amount, String units) {
    final number = NumberFormat.decimalPattern(locale);
    if (amount > 0 && amount < 1) {
      number
        ..significantDigitsInUse = true
        ..minimumSignificantDigits = 1
        ..maximumSignificantDigits = 2;
    } else {
      number.maximumFractionDigits = 1;
    }
    return l10n.timelineDoseAmount(number.format(amount), units);
  }

  static int _wholeMinutes(Duration value) =>
      (value.inSeconds / Duration.secondsPerMinute).round();
}
