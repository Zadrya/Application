// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/features/journal/application/journal_providers.dart';
import 'package:zadrya/features/reminders/application/reminder_providers.dart';
import 'package:zadrya/features/reminders/domain/reminder.dart';
import 'package:zadrya/features/reminders/domain/reminder_choices.dart';
import 'package:zadrya/features/reminders/domain/reminder_planner.dart';
import 'package:zadrya/features/reminders/presentation/reminder_widgets.dart';
import 'package:zadrya/features/settings/presentation/journal_section.dart';
import 'package:zadrya/features/settings/presentation/settings_widgets.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

/// The switch and the interval of the hydration reminder.
class HydrationSection extends ConsumerWidget {
  /// Creates the section.
  const new(this.reminders, {super.key});

  /// Every reminder that can be read.
  final List<Reminder> reminders;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final reminder = reminderInUse<HydrationReminder>(reminders);
    final minutes = reminder?.everyMinutes ?? HydrationReminder.defaultMinutes;
    final isOn = reminder?.enabled ?? false;
    String hour(int hour) => formatWallTime(context, hour * 60);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingsSectionHeading(l10n.remindersHydrationSection),
        ReminderSwitch(
          title: l10n.remindersHydrationSwitch,
          value: isOn,
          details: [
            Text(l10n.remindersHydrationAbout),
            Text(
              l10n.remindersHydrationLimits(
                hour(quietHoursStart),
                hour(quietHoursEnd),
              ),
            ),
            if (isOn && ref.watch(allIngestionsProvider.select(hasSkippedRow)))
              SettingsStatusLine(text: l10n.remindersHydrationUnreadable),
          ],
          write: (settings, {required on}) => settings.setKind(
            ReminderKind.hydration,
            (id) => HydrationReminder(id: id, enabled: on),
            on: on,
          ),
        ),
        MergeSemantics(
          child: ListTile(
            title: Text(l10n.remindersHydrationInterval),
            subtitle: Text(_label(l10n, minutes)),
            onTap: () => unawaited(_chooseInterval(context, ref, minutes)),
          ),
        ),
      ],
    );
  }

  static String _label(AppLocalizations l10n, int minutes) =>
      groupingWindowLabel(l10n, Duration(minutes: minutes));

  Future<void> _chooseInterval(
    BuildContext context,
    WidgetRef ref,
    int current,
  ) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final repository = ref.read(reminderRepositoryProvider);
    final chosen = await showDialog<int>(
      context: context,
      builder: (context) => SettingChoiceDialog<int>(
        title: l10n.remindersHydrationInterval,
        options: hydrationIntervalOptions(current),
        selected: current,
        label: (minutes) => _label(l10n, minutes),
      ),
    );
    if (chosen == null || chosen == current) return;
    try {
      // Read again: it may have been switched while the dialog was open.
      final stored = await repository.watchAll().first;
      await switch (reminderInUse<HydrationReminder>(stored.items)) {
        null => repository.create(
          (id) => HydrationReminder(id: id, everyMinutes: chosen),
        ),
        final reminder => repository.update(
          HydrationReminder(
            id: reminder.id,
            enabled: reminder.enabled,
            everyMinutes: chosen,
          ),
        ),
      };
    } on Object {
      messenger.showSnackBar(SnackBar(content: Text(l10n.remindersSaveFailed)));
    }
  }
}
