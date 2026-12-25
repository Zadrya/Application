// SPDX-License-Identifier: GPL-3.0-or-later

/// What the reminder screens offer and show
/// (docs/adr/0063-reminder-screens.md).
library;

import 'package:zadrya/features/reminders/domain/reminder.dart';

/// The hydration intervals offered, in minutes, shortest first.
const hydrationPresets = [30, 45, 60, 90, 120, 180, 240, 360];

/// The intervals to offer when [current] is in use: the presets, with an
/// imported one in its place, never rounded.
List<int> hydrationIntervalOptions(int current) =>
    {...hydrationPresets, current}.toList()..sort();

/// The whole number from 1 to [max] that [text] is, or null: nothing is rounded
/// or cut to the limit.
int? parseWholeNumber(String text, {required int max}) {
  final digits = text.trim();
  if (!RegExp(r'^[0-9]+$').hasMatch(digits)) return null;
  final number = int.tryParse(digits);
  return number == null || number < 1 || number > max ? null : number;
}

/// The reminder that stands for the kind [T] on the screen: the enabled one
/// the planner uses, which is the one with the smallest id, or the first when
/// none is on. Null when there is none.
T? reminderInUse<T extends Reminder>(Iterable<Reminder> reminders) {
  final ofKind = reminders.whereType<T>().toList()
    ..sort((a, b) => a.id.compareTo(b.id));
  return ofKind.where((reminder) => reminder.enabled).firstOrNull ??
      ofKind.firstOrNull;
}
