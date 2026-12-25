// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/widgets/leave_own_route.dart';
import 'package:zadrya/core/widgets/two_line_app_bar.dart';
import 'package:zadrya/core/widgets/wrapping_button.dart';
import 'package:zadrya/features/journal/application/journal_providers.dart';
import 'package:zadrya/features/reminders/application/reminder_providers.dart';
import 'package:zadrya/features/reminders/application/reminder_settings.dart';
import 'package:zadrya/features/reminders/domain/reminder.dart';
import 'package:zadrya/features/reminders/presentation/reminder_widgets.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

/// What the forms of a reminder share: saving once, deleting, and closing
/// only themselves.
mixin ReminderForm<W extends ConsumerStatefulWidget>
    on ConsumerState<W>, LeaveOwnRoute<W> {
  bool _isSubmitted = false;
  bool _isBusy = false;

  /// Whether the user has tried to save, so that what is missing is told.
  bool get isSubmitted => _isSubmitted;

  /// Whether it is being saved or deleted.
  bool get isBusy => _isBusy;

  /// Stores what [build] makes: a new reminder, which is turned on, or the new
  /// values of [old]. A null [build] means that something is missing, which
  /// the form tells from then on.
  Future<void> save(Reminder? old, Reminder Function(String id)? build) async {
    setState(() => _isSubmitted = true);
    if (build == null) return;
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _isBusy = true);
    try {
      if (old == null) {
        final permission = await ref
            .read(reminderSettingsProvider)
            .turnOn((repository) => repository.create(build));
        sayIfNotAllowed(messenger, l10n, permission);
      } else {
        await ref.read(reminderRepositoryProvider).update(build(old.id));
      }
      // Still busy on screen, so that a form that closes later never saves
      // twice.
      leaveOwnRoute();
    } on Object catch (error) {
      if (mounted) setState(() => _isBusy = false);
      messenger.showSnackBar(
        SnackBar(
          content: Text(switch (error) {
            RecordNotFound() => l10n.remindersGone,
            _ => l10n.remindersSaveFailed,
          }),
        ),
      );
    }
  }

  /// Asks [question], then deletes [reminder] and closes the form.
  Future<void> delete(Reminder reminder, String question) async {
    setState(() => _isBusy = true);
    final deleted = await deleteReminder(
      context,
      ref,
      id: reminder.id,
      question: question,
    );
    if (!mounted) return;
    if (deleted) {
      leaveOwnRoute();
    } else {
      setState(() => _isBusy = false);
    }
  }
}

/// The page of a reminder form: its fields, then saving and deleting.
class ReminderFormScaffold extends StatelessWidget {
  /// Creates the page.
  const new({
    required this.title,
    required this.isNew,
    required this.onSave,
    required this.onDelete,
    required this.children,
    super.key,
  });

  /// The localized title.
  final String title;

  /// Whether saving turns a new reminder on; one that exists can be deleted.
  final bool isNew;

  /// Saves; null while it cannot be pressed.
  final VoidCallback? onSave;

  /// Deletes; null while it cannot be pressed.
  final VoidCallback? onDelete;

  /// The fields.
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: twoLineAppBar(context, title),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.symmetric(vertical: 16),
          children: [
            ...children,
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 8,
                children: [
                  WrappingButton(
                    isNew ? l10n.remindersSaveOn : l10n.remindersSave,
                    onPressed: onSave,
                  ),
                  if (!isNew)
                    WrappingButton.outlined(
                      l10n.remindersDelete,
                      onPressed: onDelete,
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
