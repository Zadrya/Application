// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:zadrya/core/time/time_zones.dart';
import 'package:zadrya/features/dataset/domain/models/substance_dataset.dart';
import 'package:zadrya/features/journal/domain/calendar_screen_rules.dart';
import 'package:zadrya/features/journal/domain/models/ingestion.dart';
import 'package:zadrya/features/journal/domain/models/ingestion_route.dart';
import 'package:zadrya/features/reminders/domain/reminder.dart';
import 'package:zadrya/features/reminders/domain/reminder_planner.dart';
import 'package:zadrya/features/substances/domain/curve/intensity_curve.dart';

typedef Json = Map<String, Object?>;

final Json fixture = jsonDecode(
  File('test/fixtures/reminders/planner.json').readAsStringSync(),
) as Json;

List<Json> listOf(Json json, String key) =>
    ((json[key] ?? const <Object?>[]) as List<Object?>).cast<Json>();

String uuid(Object? number) =>
    '019ad2a0-0000-7000-8000-${'$number'.padLeft(12, '0')}';

int number(String id) => int.parse(id.substring(24));

final Map<String, List<Roa>> roas = {
  for (final MapEntry(:key, :value) in (fixture['roas']! as Json).entries)
    key: [for (final roa in value! as List<Object?>) Roa.fromJson(roa)],
};

Reminder reminderFrom(Json json) => Reminder.fromJson(
  id: uuid(json['id']),
  kind: ReminderKind.parse(json['kind']! as String)!,
  enabled: (json['enabled'] ?? true) as bool,
  schedule: (json['schedule'] ?? const <String, Object?>{}) as Json,
  params: (json['params'] ?? const <String, Object?>{}) as Json,
);

Ingestion ingestionFrom(Json json) => Ingestion(
  id: uuid(json['id']),
  experienceId: uuid(json['experience'] ?? 1),
  substanceRef: (json['substance'] ?? 'Example') as String,
  route: IngestionRoute.parse((json['route'] ?? 'oral') as String),
  units: 'mg',
  startAt: DateTime.parse(json['at']! as String),
  endAt: json['end'] == null ? null : DateTime.parse(json['end']! as String),
  zoneId: (json['zone'] ?? 'Europe/Madrid') as String,
  consumerName: json['who'] as String?,
  isPlanned: (json['planned'] ?? false) as bool,
);

List<PlannedNotification> planOf(Json c) {
  final zone = tz.getLocation((c['zone'] ?? 'Europe/Madrid') as String);
  return planNotifications(
    reminders: listOf(c, 'reminders').map(reminderFrom),
    ingestions: listOf(c, 'ingestions').map(ingestionFrom),
    now: DateTime.parse(c['now']! as String),
    offsetAt: (instant) => tz.TZDateTime.from(instant, zone).timeZoneOffset,
    timelineOf: (ingestion) => SubstanceTimeline.build(
      ingestions: [ingestion],
      roa: roas[ingestion.substanceRef]!
          .where((roa) => DatasetRoute(roa.route) == ingestion.route)
          .firstOrNull,
    ),
    activeUntil: (ingestion) =>
        calendarActiveUntil(ingestion, roas[ingestion.substanceRef]),
    localDateOf: (ingestion) {
      final local = tz.TZDateTime.from(
        ingestion.startAt,
        tz.getLocation(ingestion.zoneId),
      );
      return DateTime.utc(local.year, local.month, local.day);
    },
    justLogged: {
      for (final id in (c['justLogged'] ?? const <Object?>[]) as List<Object?>)
        uuid(id),
    },
    limit: (c['limit'] ?? maxPendingNotifications) as int,
  );
}

Json viewOf(PlannedNotification n) => {
  'at': n.at.toIso8601String().replaceFirst(':00.000Z', 'Z'),
  'kind': n.kind.name,
  'reminder': number(n.reminderId),
  if (n.experienceId case final id?) 'experience': number(id),
  'substance': ?n.substanceRef,
  if (n.isEstimate) 'estimate': true,
};

void main() {
  setUpAll(initializeTimeZoneDatabase);

  for (final section in [
    'hydration',
    'supplement',
    'redose',
    'frequency',
    'all',
  ]) {
    group(section, () {
      for (final c in listOf(fixture, section)) {
        test('${c['name']} (${c['source']})', () {
          final plan = planOf(c);
          expect(plan.map(viewOf), c['expect']);
          expect(plan.map((n) => n.at.isUtc), everyElement(isTrue));
          // The order of what is stored changes nothing.
          expect(
            planOf({
              ...c,
              'reminders': listOf(c, 'reminders').reversed.toList(),
              'ingestions': listOf(c, 'ingestions').reversed.toList(),
            }),
            plan,
          );
        });
      }
    });
  }

  test('one supplement fills the 64 notifications iOS keeps, a day each', () {
    final plan = planOf({
      'now': '2026-12-01T20:00Z',
      'reminders': [
        {
          'id': 1,
          'kind': 'supplement',
          'schedule': {'minuteOfDay': 540},
          'params': {'label': ''},
        },
      ],
    });
    expect(plan, hasLength(64));
    expect(plan.first.at, DateTime.utc(2026, 12, 2, 8));
    // Summer time has not started yet on 2027-02-03.
    expect(plan.last.at, DateTime.utc(2027, 2, 3, 8));
  });

  test('a redose alert after 42 hours keeps its place among the 64', () {
    final plan = planOf({
      'now': '2026-12-01T18:00Z',
      'reminders': [
        {
          'id': 1,
          'kind': 'hydration',
          'schedule': {'everyMinutes': 30},
        },
        {'id': 2, 'kind': 'redose'},
      ],
      'ingestions': [
        {'id': 1, 'substance': 'Long', 'at': '2026-12-01T18:00Z'},
      ],
    });
    expect(plan, hasLength(64));
    expect(plan.last.kind, ReminderKind.redose);
    expect(plan.last.at, DateTime.utc(2026, 12, 3, 12));
    // Hydration has all the other places: 63 half hours.
    expect(plan[62].at, DateTime.utc(2026, 12, 3, 1, 30));
  });

  test('a date that is not a civil date is refused', () {
    expect(
      () => planNotifications(
        reminders: [
          FrequencyAlert(
            id: uuid(1),
            enabled: true,
            substanceRef: 'Example',
            uses: 1,
            windowDays: 1,
          ),
        ],
        ingestions: [
          ingestionFrom(const {'id': 1, 'at': '2026-12-01T18:00Z'}),
        ],
        now: DateTime.utc(2026, 12, 1, 20),
        offsetAt: (_) => Duration.zero,
        timelineOf: (_) => fail('not needed'),
        activeUntil: (ingestion) => ingestion.startAt,
        localDateOf: (ingestion) => ingestion.startAt,
      ),
      throwsArgumentError,
    );
  });

  test('notifications differ by each value', () {
    PlannedNotification make({
      int hour = 1,
      ReminderKind kind = ReminderKind.redose,
      int reminder = 1,
      int experience = 1,
      String substance = 'Example',
      bool isEstimate = false,
    }) => PlannedNotification(
      at: DateTime.utc(2026, 12, 1, hour),
      kind: kind,
      reminderId: uuid(reminder),
      experienceId: uuid(experience),
      substanceRef: substance,
      isEstimate: isEstimate,
    );
    expect(make(), make());
    expect(make().hashCode, make().hashCode);
    for (final other in [
      make(hour: 2),
      make(kind: ReminderKind.frequency),
      make(reminder: 2),
      make(experience: 2),
      make(substance: 'Total'),
      make(isEstimate: true),
    ]) {
      expect(other, isNot(make()));
    }
  });
}
