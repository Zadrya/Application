// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/widgets/holds_tab.dart';
import 'package:zadrya/core/widgets/leave_own_route.dart';
import 'package:zadrya/features/reminders/domain/reminder.dart';
import 'package:zadrya/features/reminders/presentation/reminder_form.dart';
import 'package:zadrya/features/reminders/presentation/reminder_widgets.dart';
import 'package:zadrya/features/reminders/presentation/supplement_section.dart';
import 'package:zadrya/features/settings/domain/custom_unit_input.dart';
import 'package:zadrya/features/settings/presentation/settings_widgets.dart';
import 'package:zadrya/features/surfaces/application/name_visibility_provider.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

/// The form of a supplement reminder: a new one, or [reminder], which can be
/// deleted here too.
class SupplementFormScreen extends ConsumerStatefulWidget {
  /// Creates the screen.
  const new({this.reminder, super.key});

  /// The reminder to change, or null for a new one.
  final SupplementReminder? reminder;

  @override
  ConsumerState<SupplementFormScreen> createState() => _SupplementFormState();
}

class _SupplementFormState extends ConsumerState<SupplementFormScreen>
    with
        LeaveOwnRoute<SupplementFormScreen>,
        HoldsTab<SupplementFormScreen>,
        ReminderForm<SupplementFormScreen> {
  late final _label = TextEditingController(text: widget.reminder?.label);
  late int? _minuteOfDay = widget.reminder?.minuteOfDay;

  @override
  void dispose() {
    _label.dispose();
    super.dispose();
  }

  Future<void> _pickTime() async {
    final minute = _minuteOfDay;
    final picked = await showTimePicker(
      context: context,
      initialTime: minute == null
          ? const TimeOfDay(hour: 9, minute: 0)
          : TimeOfDay(
              hour: minute ~/ Duration.minutesPerHour,
              minute: minute % Duration.minutesPerHour,
            ),
    );
    if (picked == null || !mounted) return;
    setState(
      () =>
          _minuteOfDay = picked.hour * Duration.minutesPerHour + picked.minute,
    );
  }

  /// What makes the reminder of the form as it is now, or null while something
  /// is missing.
  Reminder Function(String id)? _read() {
    final minuteOfDay = _minuteOfDay;
    if (minuteOfDay == null) return null;
    final label = cleanUnitLabel(_label.text) ?? '';
    return (id) => SupplementReminder(
      id: id,
      enabled: widget.reminder?.enabled ?? true,
      minuteOfDay: minuteOfDay,
      label: label,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final reminder = widget.reminder;
    final minuteOfDay = _minuteOfDay;
    return ReminderFormScaffold(
      title: reminder == null
          ? l10n.remindersSupplementAdd
          : l10n.remindersSupplementEdit,
      isNew: reminder == null,
      onSave: isBusy ? null : () => unawaited(save(reminder, _read())),
      onDelete: isBusy || reminder == null
          ? null
          : () => unawaited(
              delete(
                reminder,
                l10n.remindersDeleteQuestion(
                  supplementAndTime(context, reminder),
                ),
              ),
            ),
      children: [
        MergeSemantics(
          child: ListTile(
            title: Text(l10n.remindersTimeLabel),
            subtitle: minuteOfDay != null
                ? Text(formatWallTime(context, minuteOfDay))
                : isSubmitted
                ? SettingsStatusLine(text: l10n.remindersTimeChoose)
                : Text(l10n.remindersTimeChoose),
            trailing: const Icon(Icons.schedule),
            onTap: () => unawaited(_pickTime()),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: TextField(
            controller: _label,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              labelText: l10n.remindersSupplementLabel,
              helperText: ref.watch(substanceNamesVisibleProvider)
                  ? l10n.remindersSupplementLabelHelper
                  : l10n.remindersSupplementLabelHidden,
              helperMaxLines: 6,
            ),
          ),
        ),
      ],
    );
  }
}
