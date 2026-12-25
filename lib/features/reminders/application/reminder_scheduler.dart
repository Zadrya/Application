// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:zadrya/core/time/time_providers.dart';
import 'package:zadrya/features/dataset/application/active_dataset.dart';
import 'package:zadrya/features/journal/application/journal_providers.dart';
import 'package:zadrya/features/onboarding/application/launch_controller.dart';
import 'package:zadrya/features/reminders/application/notification_gateway.dart';
import 'package:zadrya/features/reminders/application/reminder_plan.dart';
import 'package:zadrya/features/reminders/application/reminder_providers.dart';
import 'package:zadrya/features/reminders/domain/reminder.dart';
import 'package:zadrya/features/substances/application/substance_catalog.dart';

part 'reminder_scheduler.g.dart';

/// Keeps the pending notifications in step with the reminders and the journal
/// (docs/adr/0054-reminder-model-and-planner.md, Scheduling): it reads what a
/// plan needs, has it computed and gives it to the [NotificationGateway].
///
/// It plans each time the launch becomes ready, after every change of what a
/// plan reads, and when the app comes back from the background. Nothing waits
/// for it, and none of its failures reaches anyone: what is pending then stays
/// until the next plan, except the redose alerts, which go as soon as a change
/// can move them: a missing one is safer than an early one. It never asks for
/// the permission.
///
/// The state is whether the last plan could not be made, for the screens: the
/// reminders may then not come as planned. What the system did with a plan is
/// the state of the [NotificationGateway].
///
/// `ZadryaApp` keeps it for the whole run.
@Riverpod(keepAlive: true)
class ReminderScheduler extends _$ReminderScheduler {
  /// How long a change waits for the ones that come with it.
  static const burst = Duration(milliseconds: 300);

  /// When a plan that failed is made again. After the last one only a new
  /// reason to plan does.
  static const retries = [
    Duration(seconds: 5),
    Duration(seconds: 30),
    Duration(minutes: 2),
  ];

  /// How long a plan may take. One that never ends would block the others.
  static const limit = Duration(seconds: 30);

  /// One number for each time the launch is ready, or leaves it: work of an
  /// earlier one never reaches the gateway.
  int _run = 0;
  List<StreamSubscription<void>>? _changes;
  Timer? _timer;
  Timer? _retry;
  int _retried = 0;

  /// The [_run] a plan is being made in, and whether something changed since
  /// it began to read.
  int? _planning;
  bool _again = false;

  /// How many changes could move an alert about a dose.
  int _moves = 0;

  /// The doses logged since the last plan.
  final Set<String> _logged = {};

  @override
  bool build() {
    // Not `ref.listen`: Riverpod pauses it while nothing listens to this
    // notifier.
    // Before any plan: it removes names that are hidden at every start, also
    // when nothing can be planned.
    final container = ref.container..read(notificationGatewayProvider);
    final launch = container.listen(
      launchControllerProvider,
      (_, launch) => _follow(launch),
      fireImmediately: true,
    );
    final dataset = container.listen(
      chosenDatasetProvider,
      (_, _) => _alertsMayMove(),
    );
    // Only back from the background, where the zone can have changed and
    // supplements run out: not after each notification shade.
    final lifecycle = AppLifecycleListener(onRestart: _planSoon);
    ref.onDispose(() {
      launch.close();
      dataset.close();
      lifecycle.dispose();
      _stop();
    });
    return false;
  }

  /// Plans now, for a user who is told that the last plan failed, or who
  /// allowed notifications since.
  void planAgain() => _planSoon();

  void _follow(LaunchState launch) {
    _stop();
    if (launch is! LaunchReady) return;
    final run = _run;
    // The providers over the launch are told of it after this, or before.
    scheduleMicrotask(() {
      if (run == _run) _start();
    });
  }

  void _stop() {
    _run++;
    _changes?.forEach((subscription) => unawaited(subscription.cancel()));
    _changes = null;
    _timer?.cancel();
    _timer = null;
    _retry?.cancel();
    _again = false;
    _logged.clear();
  }

  void _start() {
    try {
      _changes = [
        ref
            .read(reminderRepositoryProvider)
            .watchPlanChanges()
            .listen((moves) => moves ? _alertsMayMove() : _planSoon()),
        ref.read(ingestionRepositoryProvider).logged.listen((id) {
          _logged.add(id);
          _planSoon();
        }),
      ];
    } on Object {
      // No database, so nothing to plan.
      return;
    }
    state = false;
    _planSoon();
  }

  /// Before planning, which takes a while and can fail.
  void _alertsMayMove() {
    if (_changes == null) return;
    _moves++;
    unawaited(
      ref.read(notificationGatewayProvider.notifier).cancelDoseAlerts(),
    );
    _planSoon();
  }

  /// Plans once for this change and those that follow it closely.
  void _planSoon() {
    if (_changes == null) return;
    _retried = 0;
    _retry?.cancel();
    _timer ??= Timer(burst, () {
      _timer = null;
      unawaited(_plan());
    });
  }

  void _planLater() {
    if (_retried == retries.length) return;
    _retry?.cancel();
    _retry = Timer(retries[_retried++], () => unawaited(_plan()));
  }

  Future<void> _plan() async {
    final run = _run;
    if (_planning == run) {
      _again = true;
      return;
    }
    _planning = run;
    // The reads that follow see every dose that was logged by now, unless it
    // was deleted again: none of these ids is for a later plan.
    final logged = {..._logged};
    final moves = _moves;
    try {
      // The result of one that took too long is never used.
      final requests = await _requests(logged).timeout(limit);
      if (run != _run) return;
      state = false;
      _logged.removeAll(logged);
      final isCurrent = moves == _moves;
      unawaited(
        _give([
          for (final request in requests)
            // Read before a change that can move it: the next plan has it.
            if (isCurrent || !request.planned.kind.isDoseAlert) request,
        ], run),
      );
    } on Object {
      // Never its text, which can hold a name or a row.
      if (run != _run) return;
      state = true;
      unawaited(ref.read(notificationGatewayProvider.notifier).cancelUnknown());
      _planLater();
    } finally {
      if (_planning == run) _planning = null;
      if (run == _run && _again) {
        _again = false;
        _planSoon();
      }
    }
  }

  Future<List<NotificationRequest>> _requests(Set<String> logged) async {
    final stored = await ref.read(reminderRepositoryProvider).watchAll().first;
    final reminders = [
      for (final reminder in stored.items)
        if (reminder.enabled) reminder,
    ];
    if (reminders.isEmpty) return const [];
    // Read each time: nothing tells when the device moves to another zone.
    final zone = await ref.read(deviceTimeZoneProvider).current();
    if (reminders.every((reminder) => reminder is SupplementReminder)) {
      return planRequests(
        PlanInput(
          reminders: reminders,
          now: ref.read(clockProvider).now(),
          zone: zone,
        ),
      );
    }
    final journal = await ref.read(ingestionRepositoryProvider).stored();
    final custom = await ref
        .read(customSubstanceRepositoryProvider)
        .watchSubstances()
        .first;
    final catalog = await ref.read(substanceCatalogProvider.future);
    return await ref.read(planRunnerProvider)(
      PlanInput(
        reminders: reminders,
        now: ref.read(clockProvider).now(),
        zone: zone,
        journal: journal,
        roas: {
          for (final substance in journal.substanceRefs)
            substance: ?catalog.substance(substance)?.roas,
        },
        customNames: {for (final s in custom.items) s.id: s.name},
        justLogged: logged,
      ),
    );
  }

  Future<void> _give(List<NotificationRequest> requests, int run) async {
    final gateway = ref.read(notificationGatewayProvider.notifier);
    final pending = <NotificationRequest>[];
    for (final request in requests) {
      if (request.planned.kind == ReminderKind.frequency) {
        // Its time is now. One that is refused is lost: it is never repeated.
        unawaited(gateway.show(request));
      } else {
        pending.add(request);
      }
    }
    if (gateway.holds(pending)) return;
    final outcome = await gateway.replace(pending);
    // Waiting is not a failure: the gateway writes the plan by itself. Nor is
    // unknown: it has written it, and does so again if it must. Without
    // the permission, or during a wipe, only a new reason to plan helps.
    if (outcome == NotificationOutcome.failed && run == _run) _planLater();
  }
}
