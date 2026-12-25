// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/features/journal/application/journal_providers.dart';
import 'package:zadrya/features/reminders/domain/reminder.dart';
import 'package:zadrya/features/reminders/presentation/frequency_form_screen.dart';
import 'package:zadrya/features/reminders/presentation/reminder_widgets.dart';
import 'package:zadrya/features/settings/presentation/custom_units_screen.dart';
import 'package:zadrya/features/settings/presentation/settings_widgets.dart';
import 'package:zadrya/features/substances/application/substance_catalog.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

/// The frequency rules, by the name of their substance, each with its switch
/// and its form.
class FrequencySection extends ConsumerWidget {
  /// Creates the section.
  const new(this.reminders, {super.key});

  /// Every reminder that can be read.
  final List<Reminder> reminders;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final names = SubstanceNames(
      custom: ref.watch(customSubstancesProvider).value?.items ?? const [],
      catalog: ref.watch(substanceCatalogProvider).value,
      l10n: l10n,
    );
    final rules =
        [
          for (final rule in reminders.whereType<FrequencyAlert>())
            (rule, names.name(rule.substanceRef)),
        ]..sort((a, b) {
          final byName = a.$2.toLowerCase().compareTo(b.$2.toLowerCase());
          return byName != 0 ? byName : a.$1.id.compareTo(b.$1.id);
        });
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingsSectionHeading(l10n.remindersFrequencySection),
        ReminderParagraph(l10n.remindersFrequencyAbout),
        ReminderParagraph(l10n.remindersFrequencyLimits),
        if (rules.any((rule) => rule.$1.enabled) &&
            ref.watch(allIngestionsProvider.select(hasSkippedRow)))
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: SettingsStatusLine(text: l10n.remindersFrequencyUnreadable),
          ),
        for (final (rule, name) in rules)
          ReminderRow(
            key: ValueKey(rule.id),
            reminder: rule,
            name: name,
            details: [
              Text(l10n.remindersFrequencyRule(rule.uses, rule.windowDays)),
            ],
            form: (_) => FrequencyFormScreen(rule: rule, name: name),
          ),
        AddReminderButton(
          l10n.remindersFrequencyAdd,
          form: (_) => const FrequencyFormScreen(),
        ),
      ],
    );
  }
}
