// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:zadrya/features/journal/data/journal_read.dart';
import 'package:zadrya/features/onboarding/application/app_database_provider.dart';
import 'package:zadrya/features/reminders/data/reminder_repository.dart';
import 'package:zadrya/features/reminders/domain/reminder.dart';

part 'reminder_providers.g.dart';

/// The reminders and alerts (docs/adr/0054-reminder-model-and-planner.md).
@Riverpod(keepAlive: true)
ReminderRepository reminderRepository(Ref ref) =>
    ReminderRepository(ref.watch(appDatabaseProvider));

/// Every reminder, on or off, oldest first.
@riverpod
Stream<JournalRead<Reminder>> reminders(Ref ref) =>
    ref.watch(reminderRepositoryProvider).watchAll();
