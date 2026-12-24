// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/widgets.dart'
    show Locale, basicLocaleListResolution, immutable;
import 'package:zadrya/features/reminders/domain/reminder.dart';
import 'package:zadrya/features/reminders/domain/reminder_planner.dart';
import 'package:zadrya/features/settings/application/settings_providers.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

/// A planned notification and the words that name what it is about.
@immutable
final class NotificationRequest {
  /// Creates the request.
  const new(this.planned, {this.name});

  /// What to notify, and when.
  final PlannedNotification planned;

  /// The substance of an alert as the app shows it, or the label of a
  /// supplement. It reaches the system only while names may be shown.
  final String? name;
}

/// The text of a notification, and whether it holds [NotificationRequest.name].
typedef NotificationText = ({String title, String body, bool isNamed});

/// The text of [request] in the language of [strings]. Unless
/// [namesVisible], it tells neither the substance or the label nor which
/// alert it is (docs/adr/0052-substance-names-outside-the-app.md).
NotificationText notificationText(
  NotificationRequest request,
  AppLocalizations strings, {
  required bool namesVisible,
}) {
  final name = request.name;
  final kind = request.planned.kind;
  final isNamed =
      namesVisible &&
      name != null &&
      name.trim().isNotEmpty &&
      kind != ReminderKind.hydration;
  return (
    title: strings.notificationTitle,
    body: switch (kind) {
      ReminderKind.hydration => strings.notificationHydration,
      _ when !isNamed => strings.notificationNeutral,
      ReminderKind.supplement => strings.notificationSupplement(name),
      ReminderKind.redose when request.planned.isEstimate =>
        strings.notificationRedoseApproximate(name),
      ReminderKind.redose => strings.notificationRedose(name),
      ReminderKind.frequency => strings.notificationFrequency(name),
    },
    isNamed: isNamed,
  );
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
