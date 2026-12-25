// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:isolate';

import 'package:meta/meta.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:zadrya/core/domain/uuid_v7_text.dart';
import 'package:zadrya/core/time/time_zones.dart';
import 'package:zadrya/features/dataset/domain/models/substance_dataset.dart';
import 'package:zadrya/features/journal/data/ingestion_repository.dart';
import 'package:zadrya/features/journal/data/journal_read.dart';
import 'package:zadrya/features/reminders/application/notification_text.dart';
import 'package:zadrya/features/reminders/domain/reminder.dart';
import 'package:zadrya/features/reminders/domain/reminder_planner.dart';
import 'package:zadrya/features/stats/application/stats_view.dart';

part 'reminder_plan.g.dart';

/// What one plan is computed from: plain values only, so that they can go to
/// another isolate.
@immutable
final class PlanInput {
  /// Creates the input.
  const new({
    required this.reminders,
    required this.now,
    required this.zone,
    this.journal = const StoredIngestions([]),
    this.roas = const {},
    this.customNames = const {},
    this.justLogged = const {},
  });

  /// The reminders that are on.
  final List<Reminder> reminders;

  /// The time of the plan, in UTC.
  final DateTime now;

  /// The zone the device is in.
  final DeviceZone zone;

  /// The journal; empty when no reminder needs it.
  final StoredIngestions journal;

  /// The dataset's routes of the substances of [journal].
  final Map<String, List<Roa>> roas;

  /// The names of the custom substances, by id.
  final Map<String, String> customNames;

  /// The ids of the doses the user logged since the last plan.
  final Set<String> justLogged;
}

/// The notifications of [input], with the names they may be shown with. While
/// a row of the journal cannot be read there is no redose alert: it may be the
/// last dose.
List<NotificationRequest> planRequests(PlanInput input) {
  // Another isolate has a time zone database of its own.
  initializeTimeZoneDatabase();
  final offsetAt = deviceOffsetIn(input.zone);
  final journal = input.journal.read();
  final hasSkipped = journal.problems.any((problem) => problem is SkippedRow);
  final labels = {
    for (final reminder in input.reminders)
      if (reminder is SupplementReminder) reminder.id: reminder.label,
  };
  final zones = {
    for (final ingestion in journal.items)
      if (ingestion.isPlanned) ingestion.id: ingestion.zoneId,
  };
  return [
    for (final planned in planNotifications(
      reminders: [
        for (final reminder in input.reminders)
          if (!hasSkipped || reminder is! RedoseAlert) reminder,
      ],
      ingestions: journal.items,
      now: input.now,
      offsetAt: offsetAt,
      roasOf: (substance) => input.roas[substance],
      localDateOf: (ingestion) =>
          civilDateIn(ingestion.startAt, ingestion.zoneId).date,
      justLogged: input.justLogged,
    ))
      NotificationRequest(
        planned,
        name: switch (planned.substanceRef) {
          null => labels[planned.reminderId],
          // One whose name cannot be read has none, and its text is neutral.
          final ref when isUuidV7(ref) => input.customNames[ref],
          final ref => ref,
        },
        clock: switch (zones[planned.ingestionId]) {
          final zone? => _clockIn(planned.at, zone, offsetAt),
          null => null,
        },
      ),
  ];
}

/// The time of [instant] on the clock of [zoneId]. A zone nobody knows, or one
/// that is `UTC`, mostly because it could not be read (ADR 0026), gives that of
/// the device.
ClockTime _clockIn(DateTime instant, String zoneId, UtcOffsetAt offsetAt) {
  final location = zoneId == DeviceZone.utcFallback.id
      ? null
      : locateZone(zoneId);
  final local = location == null
      ? instant.add(offsetAt(instant))
      : tz.TZDateTime.from(instant, location);
  return (hour: local.hour, minute: local.minute);
}

/// The device's offset at an instant. The `UTC` fallback is not the device's
/// zone (ADR 0032), so the system's local time gives the offset then, as when
/// the time zone database does not know the zone.
UtcOffsetAt deviceOffsetIn(
  DeviceZone zone, {
  @visibleForTesting UtcOffsetAt systemOffset = _systemOffset,
}) {
  final location = zone.isFallback ? null : locateZone(zone.id);
  return location == null
      ? systemOffset
      : (instant) => tz.TZDateTime.from(instant, location).timeZoneOffset;
}

Duration _systemOffset(DateTime instant) => instant.toLocal().timeZoneOffset;

/// Computes the plan of a [PlanInput].
typedef PlanRunner = Future<List<NotificationRequest>> Function(
  PlanInput input,
);

/// The app's [PlanRunner]: another isolate, since a plan over a long journal
/// takes many frames (docs/adr/0054-reminder-model-and-planner.md,
/// Scheduling); tests override it.
@Riverpod(keepAlive: true)
PlanRunner planRunner(Ref ref) => _planElsewhere;

// At the top level, so that the closure holds the input and nothing else.
Future<List<NotificationRequest>> _planElsewhere(PlanInput input) =>
    Isolate.run(() => planRequests(input));
