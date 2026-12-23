// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:material_ui/material_ui.dart';
import 'package:zadrya/features/settings/application/settings_providers.dart';
import 'package:zadrya/features/settings/presentation/settings_widgets.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

/// The "Lock Screen visibility" section of Settings: whether substance
/// names are hidden outside the app
/// (docs/adr/0052-substance-names-outside-the-app.md).
class LockScreenSettingsSection extends StatelessWidget {
  /// Creates the section.
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingsSectionHeading(l10n.settingsLockScreenSection),
        SettingSwitchTile(
          settingKey: SettingKey.hideSubstanceNames,
          provider: hideSubstanceNamesSettingProvider,
          title: l10n.settingsHideNamesTitle,
          subtitle: l10n.settingsHideNamesSubtitle,
          // Names are hidden when the choice is not known (ADR 0052).
          whenUnreadable: (
            value: true,
            invalid: l10n.settingsHideNamesInvalid,
            readFailed: l10n.settingsHideNamesReadFailed,
          ),
        ),
      ],
    );
  }
}
