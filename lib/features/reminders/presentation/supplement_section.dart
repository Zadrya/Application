// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/theme/figure_styles.dart';
import 'package:zadrya/features/reminders/domain/reminder.dart';
import 'package:zadrya/features/reminders/presentation/reminder_widgets.dart';
import 'package:zadrya/features/reminders/presentation/supplement_form_screen.dart';
import 'package:zadrya/features/settings/presentation/settings_widgets.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

/// The supplement reminders, by time of day, each with its switch and its
/// form.
class SupplementSection extends StatelessWidget {
  /// Creates the section.
  const new(this.reminders, {super.key});

  /// Every reminder that can be read.
  final List<Reminder> reminders;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final supplements = reminders.whereType<SupplementReminder>().toList()
      ..sort((a, b) {
        final byTime = a.minuteOfDay.compareTo(b.minuteOfDay);
        return byTime != 0 ? byTime : a.id.compareTo(b.id);
      });
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingsSectionHeading(l10n.remindersSupplementSection),
        ReminderParagraph(l10n.remindersSupplementAbout),
        ReminderParagraph(l10n.remindersSupplementLimits),
        for (final supplement in supplements)
          ReminderRow(
            key: ValueKey(supplement.id),
            reminder: supplement,
            name: supplementName(l10n, supplement),
            label: supplementAndTime(context, supplement),
            details: [
              Text(
                formatWallTime(context, supplement.minuteOfDay),
                style: FigureStyles.of(context).time,
              ),
            ],
            form: (_) => SupplementFormScreen(reminder: supplement),
          ),
        AddReminderButton(
          l10n.remindersSupplementAdd,
          form: (_) => const SupplementFormScreen(),
        ),
      ],
    );
  }
}

/// The name of [supplement] and its time, since two can have the same name.
String supplementAndTime(BuildContext context, SupplementReminder supplement) {
  final l10n = AppLocalizations.of(context);
  return l10n.remindersNameAndTime(
    supplementName(l10n, supplement),
    formatWallTime(context, supplement.minuteOfDay),
  );
}

/// The user's words for [supplement], or that it has none.
String supplementName(AppLocalizations l10n, SupplementReminder supplement) =>
    supplement.label.trim().isEmpty
    ? l10n.remindersSupplementUnnamed
    : supplement.label;
