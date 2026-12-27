// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/widgets/holds_tab.dart';
import 'package:zadrya/core/widgets/leave_own_route.dart';
import 'package:zadrya/features/reminders/domain/reminder.dart';
import 'package:zadrya/features/reminders/domain/reminder_choices.dart';
import 'package:zadrya/features/reminders/presentation/reminder_form.dart';
import 'package:zadrya/features/settings/presentation/new_custom_unit_screen.dart';
import 'package:zadrya/features/settings/presentation/settings_widgets.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

/// The form of a frequency rule: a new one, or [rule], whose substance stays
/// and which can be deleted here too. It suggests no number
/// (docs/adr/0063-reminder-screens.md, "Frequency rules").
class FrequencyFormScreen extends ConsumerStatefulWidget {
  /// Creates the screen; a [rule] comes with the [name] of its substance.
  const new({this.rule, this.name = '', super.key});

  /// The rule to change, or null for a new one.
  final FrequencyAlert? rule;

  /// The name of the substance of [rule].
  final String name;

  @override
  ConsumerState<FrequencyFormScreen> createState() => _FrequencyFormState();
}

class _FrequencyFormState extends ConsumerState<FrequencyFormScreen>
    with
        LeaveOwnRoute<FrequencyFormScreen>,
        ReminderForm<FrequencyFormScreen>,
        HoldsTab<FrequencyFormScreen> {
  late final _uses = TextEditingController(text: _initial(widget.rule?.uses));
  late final _days = TextEditingController(
    text: _initial(widget.rule?.windowDays),
  );
  SubstanceChoice? _substance;

  static String _initial(int? number) => number?.toString() ?? '';

  @override
  void dispose() {
    _uses.dispose();
    _days.dispose();
    super.dispose();
  }

  Future<void> _pickSubstance() async {
    final chosen = await Navigator.of(context).push(
      MaterialPageRoute<SubstanceChoice>(
        fullscreenDialog: true,
        builder: (_) => const SubstancePickerScreen(),
      ),
    );
    if (chosen != null && mounted) setState(() => _substance = chosen);
  }

  /// What makes the rule of the form as it is now, or null while something is
  /// missing or not a number.
  Reminder Function(String id)? _read() {
    final substanceRef = widget.rule?.substanceRef ?? _substance?.ref;
    final uses = parseWholeNumber(_uses.text, max: FrequencyAlert.maxUses);
    final days = parseWholeNumber(
      _days.text,
      max: FrequencyAlert.maxWindowDays,
    );
    if (substanceRef == null || uses == null || days == null) return null;
    return (id) => FrequencyAlert(
      id: id,
      enabled: widget.rule?.enabled ?? true,
      substanceRef: substanceRef,
      uses: uses,
      windowDays: days,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final rule = widget.rule;
    return ReminderFormScaffold(
      title: rule == null
          ? l10n.remindersFrequencyAdd
          : l10n.remindersFrequencyEdit,
      isNew: rule == null,
      onSave: isBusy ? null : () => unawaited(save(rule, _read())),
      onDelete: isBusy || rule == null
          ? null
          : () => unawaited(
              delete(rule, l10n.remindersDeleteRuleQuestion(widget.name)),
            ),
      children: [
        if (rule != null)
          ListTile(
            title: Text(l10n.remindersFrequencySubstance),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [Text(widget.name), Text(l10n.remindersFrequencyFixed)],
            ),
          )
        else
          MergeSemantics(
            child: ListTile(
              title: Text(l10n.remindersFrequencySubstance),
              subtitle: switch (_substance) {
                final substance? => Text(substance.name),
                null when isSubmitted => SettingsStatusLine(
                  text: l10n.remindersFrequencyChoose,
                ),
                null => Text(l10n.remindersFrequencyChoose),
              },
              trailing: const Icon(Icons.chevron_right),
              onTap: () => unawaited(_pickSubstance()),
            ),
          ),
        _NumberField(
          controller: _uses,
          max: FrequencyAlert.maxUses,
          label: l10n.remindersFrequencyUses,
          helper: l10n.remindersFrequencyUsesHelper,
          isSubmitted: isSubmitted,
        ),
        _NumberField(
          controller: _days,
          max: FrequencyAlert.maxWindowDays,
          label: l10n.remindersFrequencyDays,
          helper: l10n.remindersFrequencyDaysHelper,
          isSubmitted: isSubmitted,
        ),
      ],
    );
  }
}

/// A field for a whole number from 1 to [max]. It says what is wrong with what
/// was typed at once, and with an empty one after the user tried to save. The
/// [helper] stays beside that.
class _NumberField extends StatelessWidget {
  const new({
    required this.controller,
    required this.max,
    required this.label,
    required this.helper,
    required this.isSubmitted,
  });

  final TextEditingController controller;
  final int max;
  final String label;
  final String helper;
  final bool isSubmitted;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
    child: ValueListenableBuilder(
      valueListenable: controller,
      builder: (context, value, _) {
        final isWrong = parseWholeNumber(value.text, max: max) == null;
        final theme = Theme.of(context);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 4,
          children: [
            TextField(
              controller: controller,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: label,
                errorText:
                    isWrong && (isSubmitted || value.text.trim().isNotEmpty)
                    ? AppLocalizations.of(context).remindersWholeNumber(max)
                    : null,
                errorMaxLines: 6,
              ),
            ),
            // Not the helper of the field, which an error replaces.
            Text(
              helper,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        );
      },
    ),
  );
}
