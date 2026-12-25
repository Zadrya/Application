// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/features/journal/application/journal_providers.dart';
import 'package:zadrya/features/reminders/domain/reminder.dart';
import 'package:zadrya/features/reminders/domain/reminder_choices.dart';
import 'package:zadrya/features/reminders/presentation/reminder_widgets.dart';
import 'package:zadrya/features/settings/presentation/settings_widgets.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

/// The switch of the redose alert, which has no setting of its own.
class RedoseSection extends ConsumerWidget {
  /// Creates the section.
  const new(this.reminders, {super.key});

  /// Every reminder that can be read.
  final List<Reminder> reminders;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final isOn = reminderInUse<RedoseAlert>(reminders)?.enabled ?? false;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingsSectionHeading(l10n.remindersRedoseSection),
        ReminderSwitch(
          title: l10n.remindersRedoseSwitch,
          value: isOn,
          details: [
            Text(l10n.remindersRedoseAbout),
            Text(l10n.remindersRedoseLimits),
            // Such a row may be the last dose, so nothing is planned
            // (docs/adr/0054-reminder-model-and-planner.md, Scheduling).
            if (isOn && ref.watch(allIngestionsProvider.select(_hasSkipped)))
              SettingsStatusLine(text: l10n.remindersRedoseUnreadable),
          ],
          write: (settings, {required on}) => settings.setKind(
            (id) => RedoseAlert(id: id, enabled: on),
            on: on,
          ),
        ),
      ],
    );
  }

  static bool _hasSkipped(AsyncValue<JournalRead<Object>> read) =>
      read.value?.problems.any((problem) => problem is SkippedRow) ?? false;
}
