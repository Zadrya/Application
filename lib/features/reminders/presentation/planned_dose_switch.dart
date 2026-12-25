// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/features/journal/application/journal_providers.dart';
import 'package:zadrya/features/reminders/application/notification_gateway.dart';
import 'package:zadrya/features/reminders/application/reminder_providers.dart';
import 'package:zadrya/features/reminders/application/reminder_settings.dart';
import 'package:zadrya/features/reminders/domain/reminder.dart';
import 'package:zadrya/features/reminders/domain/reminder_choices.dart';
import 'package:zadrya/features/reminders/presentation/reminder_widgets.dart';
import 'package:zadrya/features/settings/presentation/settings_widgets.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

/// The switch of the reminder of planned doses on the reminders screen.
class PlannedDoseSection extends ConsumerWidget {
  /// Creates the section.
  const new(this.reminders, {super.key});

  /// Every reminder that can be read.
  final List<Reminder> reminders;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final isOn = _isOn(reminders);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingsSectionHeading(l10n.remindersPlannedSection),
        ReminderSwitch(
          title: l10n.remindersPlannedSwitch,
          value: isOn,
          details: [
            Text(l10n.remindersPlannedAbout),
            Text(l10n.remindersPlannedLimits),
            if (isOn && ref.watch(allIngestionsProvider.select(hasSkippedRow)))
              SettingsStatusLine(text: l10n.remindersPlannedUnreadable),
          ],
          write: _write,
        ),
      ],
    );
  }
}

/// The same switch where a dose is planned (docs/adr/0063-reminder-screens.md,
/// "Planned doses"). It is one setting for all of them, and says so. Nothing
/// is shown until it is known whether the reminder is on.
class PlannedDoseSwitch extends ConsumerStatefulWidget {
  /// Creates the switch.
  const new({super.key});

  @override
  ConsumerState<PlannedDoseSwitch> createState() => _PlannedDoseSwitchState();
}

class _PlannedDoseSwitchState extends ConsumerState<PlannedDoseSwitch> {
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

  @override
  Widget build(BuildContext context) {
    final read = ref.watch(remindersProvider);
    final reminders = read.hasError ? null : read.value?.items;
    if (reminders == null) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context);
    final isOn = _isOn(reminders);
    return ReminderSwitch(
      title: l10n.remindersPlannedSwitch,
      value: isOn,
      contentPadding: EdgeInsets.zero,
      details: [
        Text(l10n.remindersPlannedForAll),
        if (isOn &&
            ref.watch(notificationPermissionProvider).value ==
                NotificationPermission.notAllowed)
          SettingsStatusLine(text: l10n.remindersNotAllowed),
      ],
      write: _write,
    );
  }
}

bool _isOn(List<Reminder> reminders) =>
    reminderInUse<PlannedDoseReminder>(reminders)?.enabled ?? false;

Future<NotificationPermission?> _write(
  ReminderSettings settings, {
  required bool on,
}) => settings.setKind(
  ReminderKind.planned,
  (id) => PlannedDoseReminder(id: id, enabled: on),
  on: on,
);
