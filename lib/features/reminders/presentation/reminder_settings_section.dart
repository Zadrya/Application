// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/features/settings/presentation/settings_widgets.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

/// The "Reminders and alerts" section of Settings: one row that opens their
/// own screen (docs/adr/0063-reminder-screens.md).
class ReminderSettingsSection extends StatelessWidget {
  /// Creates the section.
  const new({super.key});

  /// The location of the reminders screen, under this tab.
  static const remindersLocation = '/settings/reminders';

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingsSectionHeading(l10n.remindersTitle),
        MergeSemantics(
          child: ListTile(
            title: Text(l10n.settingsRemindersTitle),
            subtitle: Text(l10n.settingsRemindersSubtitle),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.go(remindersLocation),
          ),
        ),
      ],
    );
  }
}
