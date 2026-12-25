// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:zadrya/features/reminders/application/notification_gateway.dart';
import 'package:zadrya/features/reminders/application/reminder_providers.dart';
import 'package:zadrya/features/reminders/data/reminder_repository.dart';
import 'package:zadrya/features/reminders/domain/reminder.dart';
import 'package:zadrya/features/reminders/domain/reminder_choices.dart';

part 'reminder_settings.g.dart';

/// What keeps the reminders from coming as the user set them, or an old one
/// from going away (docs/adr/0063-reminder-screens.md, "What the screen says
/// when a reminder may not come").
enum ReminderTrouble {
  /// The user does not allow notifications.
  notAllowed,

  /// The last plan could not be made, or the system refused it.
  notPlanned,

  /// The system has not answered, so nobody knows what is pending.
  unconfirmed,

  /// Whether notifications are allowed could not be read.
  permissionUnknown,

  /// No reminder is on, and an old notification may still appear.
  leftover,
}

/// What to tell the user, or null when nothing is known to be wrong.
/// [permission] is null until it was read, and [lastPlan] is the state of the
/// [NotificationGateway].
ReminderTrouble? reminderTrouble({
  required bool anyOn,
  required NotificationPermission? permission,
  required bool planFailed,
  required NotificationOutcome? lastPlan,
}) {
  final refused = lastPlan == NotificationOutcome.failed;
  final unanswered = lastPlan == NotificationOutcome.unknown;
  if (!anyOn) {
    // A plan that failed did not cancel what was pending either.
    return planFailed || refused || unanswered
        ? ReminderTrouble.leftover
        : null;
  }
  if (permission == NotificationPermission.notAllowed) {
    return ReminderTrouble.notAllowed;
  }
  if (planFailed || refused) return ReminderTrouble.notPlanned;
  if (unanswered) return ReminderTrouble.unconfirmed;
  return permission == NotificationPermission.unknown
      ? ReminderTrouble.permissionUnknown
      : null;
}

/// Whether the user allows notifications. The user can change it in the system
/// settings, so the screen reads it again when it comes back.
@riverpod
Future<NotificationPermission> notificationPermission(Ref ref) =>
    ref.watch(notificationGatewayProvider.notifier).permission();

/// What the reminder screens do besides one write. It outlives them: the
/// question of the system can be answered after the user left.
@Riverpod(keepAlive: true)
ReminderSettings reminderSettings(Ref ref) => ReminderSettings._(ref);

/// See [reminderSettings].
final class ReminderSettings {
  new _(this._ref);

  final Ref _ref;

  /// Runs [write], which turns a reminder on. When it is the first one on, the
  /// system asks for the permission before (docs/SPEC.md, UC-09): the plan that
  /// follows the write then has the answer. A refusal does not stop the write:
  /// the screen says what it means. Returns whether notifications are allowed.
  Future<NotificationPermission> turnOn(
    Future<void> Function(ReminderRepository repository) write,
  ) async {
    // Read before the wait: a wipe meanwhile must not reach the next journal.
    final repository = _ref.read(reminderRepositoryProvider);
    final stored = await repository.watchAll().first;
    final gateway = _ref.read(notificationGatewayProvider.notifier);
    final isFirst = !stored.items.any((reminder) => reminder.enabled);
    final permission = isFirst
        ? await gateway.askPermission()
        : await gateway.permission();
    _ref.invalidate(notificationPermissionProvider);
    await write(repository);
    return permission;
  }

  /// Turns the stored reminder [id] on or off. Returns whether notifications
  /// are allowed, or null when it does not matter.
  Future<NotificationPermission?> setEnabled(
    String id, {
    required bool on,
  }) async {
    if (on) {
      return await turnOn(
        (repository) => repository.setEnabled(id, enabled: true),
      );
    }
    await _ref.read(reminderRepositoryProvider).setEnabled(id, enabled: false);
    return null;
  }

  /// Turns the only reminder of [kind], the type [T], on, which [create] makes
  /// when there is none, or every one of that kind off, at once. Returns
  /// whether notifications are allowed, or null when it does not matter.
  Future<NotificationPermission?> setKind<T extends Reminder>(
    ReminderKind kind,
    T Function(String id) create, {
    required bool on,
  }) async {
    if (on) {
      return await turnOn((repository) async {
        final stored = await repository.watchAll().first;
        await switch (reminderInUse<T>(stored.items)) {
          null => repository.create(create),
          final reminder => repository.setEnabled(reminder.id, enabled: true),
        };
      });
    }
    await _ref.read(reminderRepositoryProvider).disable(kind);
    return null;
  }

  /// Turns every reminder off, then takes back what is pending and on show.
  /// Says whether the system confirmed it. Throws, with nothing cancelled, when
  /// they cannot be turned off: the next plan would bring them back.
  Future<bool> turnAllOff() async {
    await _ref.read(reminderRepositoryProvider).disableAll();
    final outcome = await _ref
        .read(notificationGatewayProvider.notifier)
        .cancelAll();
    return outcome == NotificationOutcome.done;
  }
}
