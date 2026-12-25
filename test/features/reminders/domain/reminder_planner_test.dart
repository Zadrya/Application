// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:zadrya/core/time/time_zones.dart';
import 'package:zadrya/features/dataset/domain/models/substance_dataset.dart';
import 'package:zadrya/features/journal/domain/models/ingestion.dart';
import 'package:zadrya/features/journal/domain/models/ingestion_route.dart';
import 'package:zadrya/features/journal/domain/redose_plan.dart';
import 'package:zadrya/features/reminders/domain/reminder.dart';
import 'package:zadrya/features/reminders/domain/reminder_planner.dart';
import 'package:zadrya/features/substances/domain/curve/effect_duration.dart';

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
    roasOf: (substance) => roas[substance],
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
  if (n.ingestionId case final id?) 'ingestion': number(id),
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
    'planned',
    'all',
  ]) {
    group(section, () {
      for (final c in listOf(fixture, section)) {
        test('${c['name']} (${c['source']})', () {
          final plan = planOf(c);
          expect(plan.map(viewOf), c['expect']);
          expect(plan.map((n) => n.at.isUtc), everyElement(isTrue));
          // When a redose alert comes, the form still gives a time.
          for (final n in plan.where((n) => n.kind == ReminderKind.redose)) {
            expect(
              suggestRedoseTime(
                substanceRef: n.substanceRef!,
                consumerName: null,
                ingestions: listOf(
                  c,
                  'ingestions',
                ).map(ingestionFrom).where((i) => !i.isPlanned),
                roas: roas[n.substanceRef] ?? const [],
                now: n.at,
              ),
              isA<SuggestedRedoseTime>().having((s) => s.at, 'at', n.at),
            );
          }
          // Where the alert is silent, so is the form, planned doses included.
          if (c['form'] case final String reason) {
            expect(
              suggestRedoseTime(
                substanceRef: 'Example',
                consumerName: null,
                ingestions: listOf(c, 'ingestions').map(ingestionFrom),
                roas: roas['Example']!,
                now: DateTime.parse(c['now']! as String),
              ),
              isA<NoRedoseTime>().having((n) => n.reason.name, 'why', reason),
            );
          }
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

  test('a redose alert after 42 hours keeps its place', () {
    final plan = planOf({
      'now': '2026-12-01T18:00Z',
      'limit': 10,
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
    expect(plan, hasLength(10));
    expect(plan.last.kind, ReminderKind.redose);
    expect(plan.last.at, DateTime.utc(2026, 12, 3, 12));
    // Hydration has all the other places: 9 half hours.
    expect(plan[8].at, DateTime.utc(2026, 12, 1, 22, 30));
  });

  // Every bundled route with an active time, once and again in the morning and
  // the afternoon, alone and with coffee: whatever a new dataset says, the
  // night of MDMA keeps its reminders.
  test('no doses since the evening before take a reminder from a session of '
      'MDMA', () {
    final dataset = SubstanceDataset.fromJson(
      jsonDecode(File('assets/dataset/substances.json').readAsStringSync())
          as Json,
    );
    final roasOf = {for (final s in dataset.substances) s.name: s.roas};
    final now = DateTime.utc(2026, 12, 2, 21);
    Ingestion dose(
      int id,
      String name,
      AdministrationRoute route,
      DateTime at,
    ) => Ingestion(
      id: uuid(id),
      experienceId: uuid(id),
      substanceRef: name,
      route: DatasetRoute(route),
      units: 'mg',
      startAt: at,
      zoneId: 'UTC',
    );
    final mdma = dose(1, 'MDMA', AdministrationRoute.oral, now);
    // While MDMA is active, 360 minutes. A coffee at 09:30 can move them to
    // the half hours, so they are counted and not compared.
    int reminders(List<Ingestion> before) => [
      for (final n in planNotifications(
        reminders: [HydrationReminder(id: uuid(1), enabled: true)],
        ingestions: [...before, mdma],
        now: now,
        offsetAt: (_) => Duration.zero,
        roasOf: (name) => roasOf[name],
        localDateOf: (_) => fail('not needed'),
      ))
        if (n.at.isBefore(now.add(const Duration(hours: 6)))) n,
    ].length;
    final alone = reminders(const []);
    expect(alone, 5);
    var routes = 0;
    final silenced = <String>[];
    for (final substance in dataset.substances) {
      for (final roa in substance.roas) {
        if (EffectDuration.of(roa.duration) == null) continue;
        routes++;
        for (final hours in const [
          [-2.0],
          [-2.0, 9.5],
          [-2.0, 7.5, 14.0],
        ]) {
          for (final coffees in const [
            <double>[],
            [9.5],
            [8, 12, 16, 20],
          ]) {
            final count = reminders([
              for (final (i, hour) in hours.indexed)
                dose(
                  2 + i,
                  substance.name,
                  roa.route,
                  DateTime.utc(2026, 12, 2, 0, (hour * 60).round()),
                ),
              for (final (i, hour) in coffees.indexed)
                dose(
                  5 + i,
                  'Caffeine',
                  AdministrationRoute.oral,
                  DateTime.utc(2026, 12, 2, 0, (hour * 60).round()),
                ),
            ]);
            if (count < alone) {
              silenced.add(
                '${substance.name} ${roa.route.name}, $hours, $coffees',
              );
            }
          }
        }
      }
    }
    expect(routes, greaterThan(300));
    expect(silenced, isEmpty);
  });

  // Every pair of routes of every bundled substance that has several, at many
  // distances: whatever the data misses, the alert follows the form.
  test('the redose alert never comes where the form gives no time', () {
    final dataset = SubstanceDataset.fromJson(
      jsonDecode(File('assets/dataset/substances.json').readAsStringSync())
          as Json,
    );
    final now = DateTime.utc(2026, 12, 5, 22);
    var alerts = 0;
    var silenced = 0;
    for (final substance in dataset.substances) {
      for (final first in substance.roas) {
        for (final second in substance.roas) {
          if (identical(first, second)) continue;
          for (final hours in const [1, 5, 12, 23, 25, 27, 29, 40]) {
            for (final minutes in const [0, 60, 300]) {
              Ingestion dose(int id, Roa roa, Duration ago) => Ingestion(
                id: uuid(id),
                experienceId: uuid(1),
                substanceRef: substance.name,
                route: DatasetRoute(roa.route),
                units: 'mg',
                startAt: now.subtract(ago),
                zoneId: 'Europe/Madrid',
              );
              final doses = [
                dose(1, first, Duration(hours: hours, minutes: minutes)),
                dose(2, second, Duration(minutes: minutes)),
              ];
              RedoseSuggestion form(DateTime moment) => suggestRedoseTime(
                substanceRef: substance.name,
                consumerName: null,
                ingestions: doses,
                roas: substance.roas,
                now: moment,
              );
              final plan = planNotifications(
                reminders: [RedoseAlert(id: uuid(2), enabled: true)],
                ingestions: doses,
                now: now,
                offsetAt: (_) => Duration.zero,
                roasOf: (_) => substance.roas,
                localDateOf: (_) => fail('not needed'),
              );
              final reason =
                  '${substance.name}: ${first.route.name} $hours h before '
                  '${second.route.name}, $minutes min ago';
              if (plan.isEmpty) {
                if (form(now) is NoRedoseTime) silenced++;
                continue;
              }
              alerts++;
              final at = plan.single.at;
              // The form now, when the alert comes, and at every time between.
              for (
                var moment = now;
                !moment.isAfter(at);
                moment = moment.add(const Duration(hours: 1))
              ) {
                expect(
                  form(moment),
                  isA<SuggestedRedoseTime>().having(
                    (s) => s.at.isAfter(at),
                    'later than the alert',
                    isFalse,
                  ),
                  reason: reason,
                );
              }
              expect(form(at), isA<SuggestedRedoseTime>(), reason: reason);
            }
          }
        }
      }
    }
    expect(alerts, greaterThan(1000));
    expect(silenced, greaterThan(50));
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
        roasOf: (_) => fail('not needed'),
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
