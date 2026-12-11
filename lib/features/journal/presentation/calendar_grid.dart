// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/theme/figure_styles.dart';
import 'package:zadrya/features/journal/application/calendar_providers.dart';
import 'package:zadrya/features/journal/domain/calendar_screen_rules.dart';
import 'package:zadrya/features/journal/presentation/calendar_labels.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

/// The fill and text colors of a day in intensity mode, by how many
/// ingestions started that day: none, one, two, three or more. Each pair is
/// a text pair of the theme (test/core/theme/contrast_test.dart), and the
/// cell also writes the number, so the color is never the only cue.
({Color fill, Color text})? intensityColors(ColorScheme scheme, int count) =>
    switch (count) {
      <= 0 => null,
      1 => (fill: scheme.secondaryContainer, text: scheme.onSecondaryContainer),
      2 => (fill: scheme.primaryContainer, text: scheme.onPrimaryContainer),
      _ => (fill: scheme.primary, text: scheme.onPrimary),
    };

/// The weekday initials above the grid, from the locale's first day. They
/// are left out of the semantics: each day's label names its weekday.
class CalendarWeekdays extends StatelessWidget {
  /// Creates the row.
  const new({required this.firstWeekday, super.key});

  /// `DateTime.monday` to `DateTime.sunday`.
  final int firstWeekday;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // narrowWeekdays starts on Sunday; DateTime.sunday is 7.
    final narrow = MaterialLocalizations.of(context).narrowWeekdays;
    return ExcludeSemantics(
      child: Row(
        children: [
          for (var i = 0; i < 7; i++)
            Expanded(
              child: Text(
                narrow[(firstWeekday + i) % 7],
                textAlign: TextAlign.center,
                style: theme.textTheme.labelMedium!.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// The weeks of [month], one row each.
class CalendarGrid extends StatelessWidget {
  /// Creates the grid.
  const new({
    required this.month,
    required this.today,
    required this.intensity,
    required this.names,
    required this.colors,
    required this.onOpenDay,
    super.key,
  });

  /// The month to draw.
  final CalendarMonth month;

  /// Today's date, as midnight UTC.
  final DateTime today;

  /// Whether to draw the intensity instead of the dots.
  final bool intensity;

  /// The shown name of a substance reference.
  final String Function(String substanceRef) names;

  /// The stored color of each substance, by reference.
  final Map<String, int> colors;

  /// Opens the detail of a day.
  final void Function(CalendarDay day) onOpenDay;

  @override
  Widget build(BuildContext context) {
    final days = month.days;
    final format = fullDateFormat(context);
    return Column(
      children: [
        for (var week = 0; week < days.length ~/ 7; week++)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final day in days.skip(week * 7).take(7))
                  Expanded(
                    child: CalendarDayCell(
                      day: day,
                      date: format.format(day.date),
                      isToday: day.date == today,
                      intensity: intensity,
                      names: names,
                      colors: colors,
                      onOpen: () => onOpenDay(day),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

/// One day of the grid: its number, then its dots or its intensity, and the
/// continuation and unknown zone marks.
class CalendarDayCell extends StatelessWidget {
  /// Creates the cell.
  const new({
    required this.day,
    required this.date,
    required this.isToday,
    required this.intensity,
    required this.names,
    required this.colors,
    required this.onOpen,
    super.key,
  });

  /// The day.
  final CalendarDay day;

  /// The day's full date, for its label.
  final String date;

  /// Whether it is today.
  final bool isToday;

  /// Whether to draw the intensity instead of the dots.
  final bool intensity;

  /// The shown name of a substance reference.
  final String Function(String substanceRef) names;

  /// The stored color of each substance, by reference.
  final Map<String, int> colors;

  /// Opens the day's detail.
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final level = intensity ? intensityColors(scheme, day.intensity) : null;
    final textColor =
        level?.text ??
        (day.isInMonth ? scheme.onSurface : scheme.onSurfaceVariant);
    final numberStyle = FigureStyles.tabular(theme.textTheme.bodyMedium)
        .copyWith(
          color: textColor,
          fontWeight: isToday ? FontWeight.w700 : FontWeight.w400,
        );
    final dots = calendarDots(day.substances);
    final hasContinuation = day.experiences.any((e) => e.isContinuation);
    return Semantics(
      button: true,
      label: dayLabel(
        l10n,
        day,
        date: date,
        names: [for (final s in day.substances) names(s)],
        isToday: isToday,
      ),
      onTapHint: l10n.calendarOpenDayHint,
      excludeSemantics: true,
      // The whole cell is the tap target (at least 48 dp wide on a 360 dp
      // phone); the 2 dp inset is drawn inside it.
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onOpen,
          borderRadius: BorderRadius.circular(8),
          child: Padding(
            padding: const EdgeInsets.all(2),
            child: DecoratedBox(
              decoration: ShapeDecoration(
                color: level?.fill,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                  // On a fill the ring takes the fill's text color, which
                  // the contrast test checks against it.
                  side: isToday
                      ? BorderSide(
                          color: level?.text ?? scheme.primary,
                          width: 2,
                        )
                      : BorderSide.none,
                ),
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 52),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 2,
                    vertical: 4,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('${day.date.day}', style: numberStyle),
                      const SizedBox(height: 2),
                      if (intensity && day.intensity > 0)
                        Text(
                          '${day.intensity}',
                          style: FigureStyles.tabular(
                            theme.textTheme.labelMedium,
                          ).copyWith(color: textColor),
                        )
                      else if (!intensity)
                        Wrap(
                          alignment: WrapAlignment.center,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 2,
                          runSpacing: 2,
                          children: [
                            for (final s in dots.shown)
                              _Dot(
                                color: colors[s] == null
                                    ? scheme.secondary
                                    : Color(colors[s]!),
                                ring: scheme.outline,
                              ),
                            if (dots.more > 0)
                              Text(
                                l10n.calendarMoreDots(dots.more),
                                style: FigureStyles.tabular(
                                  theme.textTheme.labelSmall,
                                ).copyWith(color: textColor),
                              ),
                          ],
                        ),
                      if (hasContinuation || day.hasUnresolvedZone)
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            if (hasContinuation)
                              Icon(
                                Icons.subdirectory_arrow_right,
                                size: 14,
                                color: textColor,
                              ),
                            if (day.hasUnresolvedZone)
                              Icon(
                                Icons.help_outline,
                                size: 14,
                                color: textColor,
                              ),
                          ],
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A substance dot: its color inside a ring of the theme's outline color,
/// which reaches 3:1 on every surface whatever the substance color is.
class _Dot extends StatelessWidget {
  const new({required this.color, required this.ring});

  final Color color;
  final Color ring;

  @override
  Widget build(BuildContext context) => Container(
    width: 10,
    height: 10,
    decoration: BoxDecoration(
      color: color,
      shape: BoxShape.circle,
      border: Border.all(color: ring),
    ),
  );
}
