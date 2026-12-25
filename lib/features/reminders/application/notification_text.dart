// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/widgets.dart'
    show Locale, basicLocaleListResolution, immutable;
import 'package:zadrya/features/reminders/domain/reminder.dart';
import 'package:zadrya/features/reminders/domain/reminder_planner.dart';
import 'package:zadrya/features/settings/application/settings_providers.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

/// A time of day.
typedef ClockTime = ({int hour, int minute});

/// A planned notification and the words that name what it is about.
@immutable
final class NotificationRequest {
  /// Creates the request.
  const new(this.planned, {this.name, this.clock});

  /// What to notify, and when.
  final PlannedNotification planned;

  /// The substance of an alert as the app shows it, or the label of a
  /// supplement. It reaches the system only while names may be shown.
  final String? name;

  /// The time of a planned dose on the clock of the zone it was logged in, as
  /// the journal shows it. Null for any other kind.
  final ClockTime? clock;

  @override
  bool operator ==(Object other) =>
      other is NotificationRequest &&
      other.planned == planned &&
      other.name == name &&
      other.clock == clock;

  @override
  int get hashCode => Object.hash(planned, name, clock);
}

/// The text of a notification, and whether it is the neutral one, which may
/// stay on show while names are hidden.
typedef NotificationText = ({String title, String body, bool isNeutral});

/// The text of [request] in the language of [strings]. Unless
/// [namesVisible], every kind has the same one: a text about water would tell
/// that an experience is active (docs/adr/0055-notification-delivery.md).
/// [use24Hours] is the setting of the device.
NotificationText notificationText(
  NotificationRequest request,
  AppLocalizations strings, {
  required bool namesVisible,
  bool use24Hours = false,
}) {
  final name = request.name;
  final hasName = name != null && name.trim().isNotEmpty;
  final telling = switch (request.planned.kind) {
    _ when !namesVisible => null,
    ReminderKind.hydration => strings.notificationHydration,
    _ when !hasName => null,
    ReminderKind.supplement => strings.notificationSupplement(name),
    ReminderKind.redose when request.planned.isEstimate =>
      strings.notificationRedoseApproximate(name),
    ReminderKind.redose => strings.notificationRedose(name),
    ReminderKind.frequency => strings.notificationFrequency(name),
    ReminderKind.planned => switch (request.clock) {
      final clock? => strings.notificationPlanned(
        name,
        _clockText(clock, strings, use24Hours: use24Hours),
      ),
      null => null,
    },
  };
  return (
    title: strings.notificationTitle,
    body: telling ?? strings.notificationNeutral,
    isNeutral: telling == null,
  );
}

/// [clock] as the journal writes it. Spanish has no other form than 24 hours,
/// and the date formats of `intl` are not loaded for every language here.
String _clockText(
  ClockTime clock,
  AppLocalizations strings, {
  required bool use24Hours,
}) {
  final (:hour, :minute) = clock;
  final minutes = '$minute'.padLeft(2, '0');
  if (strings.localeName.startsWith('es')) return '$hour:$minutes';
  if (use24Hours) return '${'$hour'.padLeft(2, '0')}:$minutes';
  final half = hour < 12 ? 'AM' : 'PM';
  return '${(hour + 11) % 12 + 1}:$minutes $half';
}

/// The strings of the app's language, as `ZadryaApp` resolves it, where there
/// is no context to ask.
AppLocalizations notificationStrings(
  LanguagePreference? preference,
  List<Locale> deviceLocales,
) => lookupAppLocalizations(
  basicLocaleListResolution(switch (preference) {
    LanguagePreference.en => const [Locale('en')],
    LanguagePreference.es => const [Locale('es')],
    LanguagePreference.system || null => deviceLocales,
  }, AppLocalizations.supportedLocales),
);
