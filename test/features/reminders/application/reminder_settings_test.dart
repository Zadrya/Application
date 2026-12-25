// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/features/reminders/application/notification_gateway.dart';
import 'package:zadrya/features/reminders/application/reminder_settings.dart';

/// The table of docs/adr/0063-reminder-screens.md ("What the screen says when
/// a reminder may not come").
void main() {
  const allowed = NotificationPermission.allowed;
  const refused = NotificationPermission.notAllowed;
  const unread = NotificationPermission.unknown;
  const done = NotificationOutcome.done;
  const failed = NotificationOutcome.failed;
  const unknown = NotificationOutcome.unknown;

  for (final (anyOn, permission, planFailed, lastPlan, expected) in [
    (true, allowed, false, done, null),
    (true, null, false, null, null),
    (true, allowed, false, NotificationOutcome.waiting, null),
    (true, refused, true, failed, ReminderTrouble.notAllowed),
    (true, allowed, true, done, ReminderTrouble.notPlanned),
    (true, allowed, false, failed, ReminderTrouble.notPlanned),
    (true, unread, false, failed, ReminderTrouble.notPlanned),
    (true, unread, false, unknown, ReminderTrouble.unconfirmed),
    (true, unread, false, done, ReminderTrouble.permissionUnknown),
    (false, refused, false, done, null),
    (false, allowed, false, null, null),
    (false, allowed, true, done, ReminderTrouble.leftover),
    (false, allowed, false, failed, ReminderTrouble.leftover),
    (false, allowed, false, unknown, ReminderTrouble.leftover),
  ]) {
    test('on $anyOn, ${permission?.name}, plan failed $planFailed, '
        '${lastPlan?.name}: ${expected?.name}', () {
      expect(
        reminderTrouble(
          anyOn: anyOn,
          permission: permission,
          planFailed: planFailed,
          lastPlan: lastPlan,
        ),
        expected,
      );
    });
  }
}
