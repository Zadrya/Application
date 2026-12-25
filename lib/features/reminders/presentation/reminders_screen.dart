// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/widgets/two_line_app_bar.dart';
import 'package:zadrya/core/widgets/wrapping_button.dart';
import 'package:zadrya/features/journal/data/journal_read.dart';
import 'package:zadrya/features/reminders/application/notification_gateway.dart';
import 'package:zadrya/features/reminders/application/reminder_providers.dart';
import 'package:zadrya/features/reminders/application/reminder_scheduler.dart';
import 'package:zadrya/features/reminders/application/reminder_settings.dart';
import 'package:zadrya/features/reminders/domain/reminder.dart';
import 'package:zadrya/features/reminders/presentation/frequency_section.dart';
import 'package:zadrya/features/reminders/presentation/hydration_section.dart';
import 'package:zadrya/features/reminders/presentation/planned_dose_switch.dart';
import 'package:zadrya/features/reminders/presentation/redose_section.dart';
import 'package:zadrya/features/reminders/presentation/reminder_widgets.dart';
import 'package:zadrya/features/reminders/presentation/supplement_section.dart';
import 'package:zadrya/features/settings/presentation/settings_widgets.dart';
import 'package:zadrya/features/surfaces/application/name_visibility_provider.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

/// The reminders and alerts (UC-09): what each one does and does not do, its
/// settings, and why one may not come (docs/adr/0063-reminder-screens.md).
class RemindersScreen extends ConsumerStatefulWidget {
  /// Creates the screen.
  const new({super.key});

  @override
  ConsumerState<RemindersScreen> createState() => _RemindersScreenState();
}

class _RemindersScreenState extends ConsumerState<RemindersScreen> {
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    // The user may come back from the system settings.
    _lifecycle = AppLifecycleListener(
      onResume: () => ref.invalidate(notificationPermissionProvider),
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  /// The last plan ended without the permission, and nothing else plans again
  /// once it is given while the app stays in front.
  void _permissionRead(
    AsyncValue<NotificationPermission>? before,
    AsyncValue<NotificationPermission> read,
  ) {
    if (read.value != NotificationPermission.allowed) return;
    if (before?.value == NotificationPermission.notAllowed ||
        ref.read(notificationGatewayProvider) ==
            NotificationOutcome.notAllowed) {
      ref.read(reminderSchedulerProvider.notifier).planAgain();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    ref.listen(notificationPermissionProvider, _permissionRead);
    final reminders = ref.watch(remindersProvider);
    return Scaffold(
      appBar: twoLineAppBar(context, l10n.remindersTitle),
      body: SafeArea(
        child: reminders.hasError
            ? ListView(
                padding: const EdgeInsets.all(16),
                children: [SettingsStatusLine(text: l10n.remindersLoadFailed)],
              )
            : switch (reminders.value) {
                final read? => _Reminders(read),
                null => const Center(child: CircularProgressIndicator()),
              },
      ),
    );
  }
}

class _Reminders extends ConsumerWidget {
  const new(this.read);

  final JournalRead<Reminder> read;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final trouble = reminderTrouble(
      anyOn: read.items.any((reminder) => reminder.enabled),
      permission: ref.watch(notificationPermissionProvider).value,
      planFailed: ref.watch(reminderSchedulerProvider),
      lastPlan: ref.watch(notificationGatewayProvider),
    );
    final namesHidden =
        ref.watch(substanceNamesDecidedProvider) &&
        !ref.watch(substanceNamesVisibleProvider);
    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        if (trouble != null) ReminderTroubleNote(trouble),
        ReminderParagraph(l10n.remindersIntro),
        if (namesHidden) ReminderParagraph(l10n.remindersNamesHidden),
        RedoseSection(read.items),
        PlannedDoseSection(read.items),
        HydrationSection(read.items),
        SupplementSection(read.items),
        FrequencySection(read.items),
        if (read.problems.isNotEmpty) _UnreadableSection(read.problems),
        const _AllOffSection(),
      ],
    );
  }
}

/// The rows that cannot be read: nothing is known of them but that they are
/// there, and they can only be deleted.
class _UnreadableSection extends ConsumerWidget {
  const new(this.problems);

  final List<ReadProblem> problems;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingsSectionHeading(l10n.remindersUnreadableSection),
        for (final problem in problems)
          ListTile(
            key: ValueKey(problem.rowId),
            title: Text(l10n.remindersUnreadable),
            subtitle: Text(l10n.remindersUnreadableAbout),
            trailing: IconButton(
              tooltip: l10n.remindersDelete,
              icon: const Icon(Icons.delete_outline),
              onPressed: () => unawaited(
                deleteReminder(
                  context,
                  ref,
                  id: problem.rowId,
                  question: l10n.remindersDeleteUnreadableQuestion,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _AllOffSection extends ConsumerWidget {
  const new();

  Future<void> _turnOff(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    String message;
    try {
      message = await ref.read(reminderSettingsProvider).turnAllOff()
          ? l10n.remindersAllOffDone
          : l10n.remindersAllOffUnconfirmed;
    } on Object {
      message = l10n.remindersSaveFailed;
    }
    messenger.showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          Text(l10n.remindersAllOffAbout),
          WrappingButton.outlined(
            l10n.remindersAllOff,
            onPressed: () => unawaited(_turnOff(context, ref)),
          ),
        ],
      ),
    );
  }
}
