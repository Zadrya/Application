// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/widgets/wrapping_button.dart';
import 'package:zadrya/features/journal/application/journal_providers.dart';
import 'package:zadrya/features/reminders/application/notification_gateway.dart';
import 'package:zadrya/features/reminders/application/reminder_providers.dart';
import 'package:zadrya/features/reminders/application/reminder_scheduler.dart';
import 'package:zadrya/features/reminders/application/reminder_settings.dart';
import 'package:zadrya/features/reminders/domain/reminder.dart';
import 'package:zadrya/features/settings/presentation/settings_widgets.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

/// The switch of a reminder. It cannot be used while a change is written, so
/// that a second tap neither asks nor stores twice; it says when one fails.
class ReminderSwitch extends ConsumerStatefulWidget {
  /// Creates the switch.
  const new({
    required this.title,
    required this.value,
    required this.write,
    this.details = const [],
    this.isRule = false,
    this.contentPadding,
    super.key,
  });

  /// The localized name.
  final String title;

  /// Whether the reminder is on.
  final bool value;

  /// Stores the reminder on or off, and returns whether notifications are
  /// allowed when it is on. It may outlive the screen.
  final Future<NotificationPermission?> Function(
    ReminderSettings settings, {
    required bool on,
  })
  write;

  /// What it does, under the title.
  final List<Widget> details;

  /// Whether it is a frequency rule, of which a substance has one.
  final bool isRule;

  /// The space around it, or null for that of a list.
  final EdgeInsetsGeometry? contentPadding;

  @override
  ConsumerState<ReminderSwitch> createState() => _ReminderSwitchState();
}

class _ReminderSwitchState extends ConsumerState<ReminderSwitch> {
  bool _isBusy = false;

  Future<void> _change(bool on) async {
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context);
    setState(() => _isBusy = true);
    try {
      final permission = await widget.write(
        ref.read(reminderSettingsProvider),
        on: on,
      );
      sayIfNotAllowed(messenger, l10n, permission);
    } on Object catch (error) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(reminderFailure(l10n, error, isRule: widget.isRule)),
        ),
      );
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) => SwitchListTile(
    contentPadding: widget.contentPadding,
    value: widget.value,
    onChanged: _isBusy ? null : (on) => unawaited(_change(on)),
    // The thumb shows a mark too, so the state never depends on color.
    thumbIcon: WidgetStateProperty.resolveWith(
      (states) => Icon(
        states.contains(WidgetState.selected) ? Icons.check : Icons.close,
      ),
    ),
    title: Text(widget.title),
    subtitle: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 4,
      children: widget.details,
    ),
  );
}

/// A reminder the user named: its switch, and a button to its form.
class ReminderRow extends StatelessWidget {
  /// Creates the row.
  const new({
    required this.reminder,
    required this.name,
    required this.details,
    required this.form,
    this.label,
    super.key,
  });

  /// The reminder.
  final Reminder reminder;

  /// What the user calls it.
  final String name;

  /// What tells it from others with the same [name], for the button.
  final String? label;

  /// When or why it comes, under the name.
  final List<Widget> details;

  /// The form that changes it.
  final WidgetBuilder form;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: ReminderSwitch(
          title: name,
          value: reminder.enabled,
          isRule: reminder is FrequencyAlert,
          details: details,
          write: (settings, {required on}) =>
              settings.setEnabled(reminder.id, on: on),
        ),
      ),
      Padding(
        padding: const EdgeInsets.only(right: 8),
        child: IconButton(
          tooltip: AppLocalizations.of(context).remindersEdit(label ?? name),
          icon: const Icon(Icons.edit_outlined),
          onPressed: () => _openForm(context, form),
        ),
      ),
    ],
  );
}

/// Opens the form of a new reminder.
class AddReminderButton extends StatelessWidget {
  /// Creates the button.
  const new(this.label, {required this.form, super.key});

  /// What it adds.
  final String label;

  /// The empty form.
  final WidgetBuilder form;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
    child: WrappingButton.outlined(
      label,
      onPressed: () => _openForm(context, form),
    ),
  );
}

void _openForm(BuildContext context, WidgetBuilder form) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: form));

/// A paragraph of the reminders screen.
class ReminderParagraph extends StatelessWidget {
  /// Creates the paragraph.
  const new(this.text, {super.key});

  /// The localized text.
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
    child: Text(text),
  );
}

/// Why a reminder, or a frequency rule ([isRule]), was not stored.
String reminderFailure(
  AppLocalizations l10n,
  Object error, {
  required bool isRule,
}) => switch (error) {
  RecordNotFound(table: JournalTable.customSubstance) =>
    l10n.remindersSubstanceGone,
  RecordNotFound() => l10n.remindersGone,
  ReminderSlotTaken() when isRule => l10n.remindersSlotTaken,
  _ => l10n.remindersSaveFailed,
};

/// Says at once that a reminder just turned on cannot appear: the note that
/// stays is at the top of the list, which may not be in view.
void sayIfNotAllowed(
  ScaffoldMessengerState messenger,
  AppLocalizations l10n,
  NotificationPermission? permission,
) {
  if (permission != NotificationPermission.notAllowed) return;
  messenger.showSnackBar(SnackBar(content: Text(l10n.remindersNotAllowed)));
}

/// Why a reminder may not come, and what the user can do about it. Read out
/// as soon as it appears.
class ReminderTroubleNote extends ConsumerWidget {
  /// Creates the note.
  const new(this.trouble, {super.key});

  /// What is wrong.
  final ReminderTrouble trouble;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final (text, action) = switch (trouble) {
      ReminderTrouble.notAllowed => (
        l10n.remindersNotAllowed,
        const _OpenSettingsButton(),
      ),
      ReminderTrouble.permissionUnknown => (
        l10n.remindersPermissionUnknown,
        const _OpenSettingsButton(),
      ),
      ReminderTrouble.notPlanned => (
        l10n.remindersNotPlanned,
        OutlinedButton(
          onPressed: () =>
              ref.read(reminderSchedulerProvider.notifier).planAgain(),
          child: Text(l10n.remindersTryAgain, textAlign: TextAlign.center),
        ),
      ),
      ReminderTrouble.unconfirmed => (l10n.remindersUnconfirmed, null),
      ReminderTrouble.leftover => (l10n.remindersLeftover, null),
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8,
        children: [
          Semantics(
            container: true,
            liveRegion: true,
            child: SettingsStatusLine(text: text),
          ),
          ?action,
        ],
      ),
    );
  }
}

class _OpenSettingsButton extends ConsumerWidget {
  const new();

  Future<void> _open(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    final failure = AppLocalizations.of(context).remindersOpenSettingsFailed;
    final opened = await ref
        .read(notificationGatewayProvider.notifier)
        .openAppNotificationSettings();
    if (!opened) messenger.showSnackBar(SnackBar(content: Text(failure)));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => OutlinedButton(
    onPressed: () => unawaited(_open(context, ref)),
    child: Text(
      AppLocalizations.of(context).remindersOpenSettings,
      textAlign: TextAlign.center,
    ),
  );
}

/// Asks [question] and deletes the reminder [id] when the user confirms. Says
/// whether it is gone; a failure is told here.
Future<bool> deleteReminder(
  BuildContext context,
  WidgetRef ref, {
  required String id,
  required String question,
}) async {
  final l10n = AppLocalizations.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final repository = ref.read(reminderRepositoryProvider);
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Semantics(header: true, child: Text(question)),
      scrollable: true,
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(l10n.remindersDelete),
        ),
      ],
    ),
  );
  if (confirmed != true) return false;
  try {
    await repository.delete(id);
    return true;
  } on RecordNotFound {
    return true; // Already gone, which is what the user asked for.
  } on Object {
    messenger.showSnackBar(SnackBar(content: Text(l10n.remindersDeleteFailed)));
    return false;
  }
}

/// Whether [read] misses a row that could not be read.
bool hasSkippedRow(AsyncValue<JournalRead<Object>> read) =>
    read.value?.problems.any((problem) => problem is SkippedRow) ?? false;

/// The time [minuteOfDay] minutes after midnight, as the device writes times.
String formatWallTime(BuildContext context, int minuteOfDay) =>
    MaterialLocalizations.of(context).formatTimeOfDay(
      TimeOfDay(
        hour: minuteOfDay ~/ Duration.minutesPerHour,
        minute: minuteOfDay % Duration.minutesPerHour,
      ),
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
    );
