// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:material_ui/material_ui.dart';
import 'package:zadrya/features/reminders/presentation/reminder_settings_section.dart';
import 'package:zadrya/features/settings/presentation/about_section.dart';
import 'package:zadrya/features/settings/presentation/appearance_section.dart';
import 'package:zadrya/features/settings/presentation/data_section.dart';
import 'package:zadrya/features/settings/presentation/dataset_section.dart';
import 'package:zadrya/features/settings/presentation/journal_section.dart';
import 'package:zadrya/features/settings/presentation/lock_screen_section.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

/// The root of the Settings tab, in sections: appearance, journal, reminders
/// (ADR 0063), Lock Screen visibility (ADR 0052), data, substance data
/// (ADR 0046) and about (docs/SPEC.md, "MVP functional scope": Settings;
/// docs/adr/0029-settings-screen.md).
///
/// Each section is a widget in a file of its own and one child of the list,
/// so each of its parts needs its own semantics node: the heading and the
/// setting tiles of settings_widgets.dart have one, and any other tile goes
/// in a [MergeSemantics].
class SettingsScreen extends StatelessWidget {
  /// Creates the screen.
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Semantics(header: true, child: Text(l10n.settingsTab)),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: const [
            AppearanceSettingsSection(),
            JournalSettingsSection(),
            ReminderSettingsSection(),
            LockScreenSettingsSection(),
            DataSettingsSection(),
            DatasetSettingsSection(),
            AboutSettingsSection(),
          ],
        ),
      ),
    );
  }
}
