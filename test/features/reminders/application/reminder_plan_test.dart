// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/core/time/time_zones.dart';
import 'package:zadrya/features/journal/data/ingestion_repository.dart';
import 'package:zadrya/features/reminders/application/reminder_plan.dart';
import 'package:zadrya/features/reminders/domain/reminder.dart';

import '../../substances/presentation/screen_dataset.dart';

/// What one plan is computed from, and in which isolate
/// (docs/adr/0054-reminder-model-and-planner.md, Scheduling).
void main() {
  setUpAll(initializeTimeZoneDatabase);
  final now = DateTime.utc(2026, 12, 24, 12);
  String uuid(int n) => '019ad2a0-0000-7000-8000-${'$n'.padLeft(12, '0')}';

  PlanInput input({int doses = 1, String substance = 'MDMA'}) => PlanInput(
    reminders: [
      RedoseAlert(id: uuid(1), enabled: true),
      FrequencyAlert(
        id: uuid(2),
        enabled: true,
        substanceRef: substance,
        uses: 1,
        windowDays: 7,
      ),
    ],
    now: now,
    zone: const DeviceZone('Europe/Madrid'),
    journal: StoredIngestions([
      for (var n = 0; n < doses; n++)
        IngestionRow(
          id: uuid(100 + n),
          experienceId: uuid(50),
          substanceRef: substance,
          route: 'oral',
          units: 'mg',
          startAt: now.subtract(Duration(hours: n)).millisecondsSinceEpoch,
          tz: 'Europe/Madrid',
          isEstimate: false,
          notes: '',
          isPlanned: false,
        ),
    ]),
    roas: {for (final s in screenDataset.substances) s.name: s.roas},
    customNames: {uuid(7): 'Tea'},
    justLogged: {uuid(100)},
  );

  group('the offset of the device', () {
    Duration system(DateTime instant) => const Duration(hours: -3);

    test('is that of its zone at the instant', () {
      final offset = deviceOffsetIn(
        const DeviceZone('Europe/Madrid'),
        systemOffset: system,
      );
      expect(offset(now), const Duration(hours: 1));
      expect(offset(DateTime.utc(2026, 7)), const Duration(hours: 2));
    });

    for (final zone in [
      DeviceZone.utcFallback,
      const DeviceZone('Mars/Olympus_Mons'),
    ]) {
      test("is the system's, never the one of UTC, for $zone", () {
        expect(
          deviceOffsetIn(zone, systemOffset: system)(now),
          const Duration(hours: -3),
        );
        expect(deviceOffsetIn(zone)(now), now.toLocal().timeZoneOffset);
      });
    }

    test('is that of UTC on a device that is there', () {
      expect(
        deviceOffsetIn(const DeviceZone('UTC'), systemOffset: system)(now),
        Duration.zero,
      );
    });
  });

  test('a name is that of the dataset or of the custom substance, and none '
      'when it cannot be read', () {
    String? nameOf(String substance) =>
        planRequests(input(substance: substance)).first.name;
    expect(nameOf('MDMA'), 'MDMA');
    expect(nameOf(uuid(7)), 'Tea');
    expect(nameOf(uuid(8)), isNull);
  });

  const madrid = 'Europe/Madrid';
  const newYork = 'America/New_York';
  final winter = DateTime.utc(2026, 12, 30, 9);
  for (final (at, zone, device, expected) in [
    (winter, madrid, madrid, (hour: 10, minute: 0)),
    (winter, madrid, newYork, (hour: 10, minute: 0)),
    (winter, 'UTC', madrid, (hour: 10, minute: 0)),
    (winter, 'Mars/Olympus_Mons', newYork, (hour: 4, minute: 0)),
    // After the clocks change, the first and the second 02:30 of a night, and
    // a device whose clocks change on another day.
    (DateTime.utc(2027, 6, 30, 8), madrid, madrid, (hour: 10, minute: 0)),
    (DateTime.utc(2027, 10, 31, 0, 30), madrid, madrid, (hour: 2, minute: 30)),
    (DateTime.utc(2027, 10, 31, 1, 30), madrid, madrid, (hour: 2, minute: 30)),
    (DateTime.utc(2027, 3, 20, 9), 'UTC', newYork, (hour: 5, minute: 0)),
  ]) {
    test('a planned dose of $zone at $at has the time of its own zone, or that '
        'of the device in $device when nobody knows it', () {
      final request = planRequests(
        PlanInput(
          reminders: [PlannedDoseReminder(id: uuid(3), enabled: true)],
          now: now,
          zone: DeviceZone(device),
          journal: StoredIngestions([
            IngestionRow(
              id: uuid(100),
              experienceId: uuid(50),
              substanceRef: 'MDMA',
              route: 'oral',
              units: 'mg',
              startAt: at.millisecondsSinceEpoch,
              tz: zone,
              isEstimate: false,
              notes: '',
              isPlanned: true,
            ),
          ]),
        ),
      ).single;
      expect(request.planned.at, at);
      expect(request.clock, expected);
      expect(request.name, 'MDMA');
    });
  }

  test(
    'the app computes it in another isolate, with the same result',
    () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final long = input(doses: 2000);
      final plan = await container.read(planRunnerProvider)(long);
      expect(plan, isNotEmpty);
      expect(plan, planRequests(long));
    },
  );
}
