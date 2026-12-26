// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:zadrya/core/domain/substance_colors.dart';
import 'package:zadrya/core/platform/platform_locales.dart';
import 'package:zadrya/features/journal/application/calendar_providers.dart';
import 'package:zadrya/features/journal/domain/models/checks.dart';
import 'package:zadrya/features/journal/domain/models/ingestion.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

/// The name shown for [substanceRef]: a custom substance's name from
/// [customNames], a dataset substance's own name, or, for a custom
/// substance whose name cannot be read (a reference that is a UUIDv7, the
/// same test as the journal search's), a phrase that says so with the last
/// characters of its id, so that two of them can be told apart.
String substanceName(
  AppLocalizations l10n,
  Map<String, String> customNames,
  String substanceRef,
) =>
    customNames[substanceRef] ??
    (isUuidV7(substanceRef)
        ? l10n.calendarUnknownCustomSubstance(
            substanceRef.substring(substanceRef.length - 4),
          )
        : substanceRef);

/// The first day of the week of the device's locale (its language and
/// region), as `DateTime.monday` to `DateTime.sunday`: Monday in en-GB,
/// Sunday in en-US and es-MX, even though the app shows only English or
/// Spanish (docs/adr/0032-calendar-screen.md, Week start). It watches the
/// device's locales through [platformLocalesProvider], so a change of
/// region within one language (en-US to en-GB) rebuilds the caller.
int firstWeekdayOf(BuildContext context, WidgetRef ref) {
  final appLocale = Localizations.localeOf(context);
  final locales = ref.watch(platformLocalesProvider);
  return firstWeekdayForLocale(
    locales.isEmpty ? appLocale.toLanguageTag() : locales.first.toLanguageTag(),
  );
}

/// The first day of the week of the locale [tag] ("en-GB", "es_MX") from
/// the CLDR data in intl (`DateSymbols.FIRSTDAYOFWEEK`, 0 for Monday), or
/// of its language when intl has no entry for the region; Monday, the ISO
/// week start, when it knows neither.
int firstWeekdayForLocale(String tag) {
  final verified = Intl.verifiedLocale(
    tag.replaceAll('-', '_'),
    _firstDays.containsKey,
    onFailure: (_) => null,
  );
  final firstDay = verified == null ? 0 : _firstDays[verified]!;
  return firstDay + 1;
}

/// Each intl locale's first day of the week, read once.
final Map<String, int> _firstDays = {
  for (final MapEntry(:key, :value) in dateTimeSymbolMap().entries)
    key: value.FIRSTDAYOFWEEK,
};

/// The formatter of a calendar day's full date ("Friday, December 11,
/// 2026").
DateFormat fullDateFormat(BuildContext context) =>
    DateFormat.yMMMMEEEEd(Localizations.localeOf(context).toLanguageTag());

/// The full date of a calendar day ("Friday, December 11, 2026").
String fullDate(BuildContext context, DateTime date) =>
    fullDateFormat(context).format(date);

/// The local time of [instant] in the zone [ingestion] was logged in, with
/// the date when it is not [day], and the zone: the times the user saw when
/// logging (docs/adr/0021-calendar-aggregation.md, Consequences). A zone
/// that is not known, or that could not be read ([zoneUnreadable], read as
/// `UTC` by the data layer), gives the UTC time marked as such, never as a
/// fact about the zone.
String loggedTime(
  BuildContext context,
  Ingestion ingestion,
  DateTime instant,
  DateTime day, {
  bool zoneUnreadable = false,
}) {
  final l10n = AppLocalizations.of(context);
  final material = MaterialLocalizations.of(context);
  final location = !zoneUnreadable && tz.timeZoneDatabase.isInitialized
      ? tz.timeZoneDatabase.locations[ingestion.zoneId]
      : null;
  final local = location == null
      ? instant
      : tz.TZDateTime.from(instant, location);
  final time = material.formatTimeOfDay(
    TimeOfDay(hour: local.hour, minute: local.minute),
    alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
  );
  final date = DateTime.utc(local.year, local.month, local.day);
  final when = date == day
      ? time
      : l10n.calendarDateAndTime(
          DateFormat.MMMEd(Localizations.localeOf(context).toLanguageTag())
              .format(date),
          time,
        );
  return location == null
      ? l10n.calendarTimeZoneUnknown(when)
      : l10n.calendarTimeInZone(when, ingestion.zoneId);
}

/// What a screen reader says for a day cell: the date, the substances or
/// that nothing was logged, how many ingestions started, and the marks the
/// cell draws, so no color or icon is the only cue.
///
/// [date] is the day's full date, from one formatter per grid
/// ([fullDateFormat]), so a page builds no formatter per cell.
String dayLabel(
  AppLocalizations l10n,
  CalendarDay day, {
  required String date,
  required List<String> names,
  required bool isToday,
}) {
  final dateText = isToday ? l10n.calendarDateToday(date) : date;
  if (day.experiences.isEmpty) return l10n.calendarDayEmpty(dateText);
  return [
    l10n.calendarDayContent(dateText, names.join(', ')),
    l10n.calendarStarted(day.intensity),
    if (day.experiences.any((e) => e.isContinuation)) l10n.calendarContinuation,
    if (day.hasUnresolvedZone) l10n.calendarDayZoneUnknown,
  ].join('. ');
}

/// The name of [family]: its class as the dataset has it, or that it has none
/// of those.
String substanceFamilyName(AppLocalizations l10n, SubstanceFamily family) =>
    switch (family.className) {
      final name? => l10n.psychoactiveClassName(name),
      null => l10n.substanceColorOtherClasses,
    };
