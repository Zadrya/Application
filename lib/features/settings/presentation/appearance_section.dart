// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:material_ui/material_ui.dart';
import 'package:zadrya/features/settings/application/settings_providers.dart';
import 'package:zadrya/features/settings/presentation/settings_widgets.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

/// The "Appearance" section of Settings: the theme and the language
/// (docs/adr/0029-settings-screen.md).
class AppearanceSettingsSection extends StatelessWidget {
  /// Creates the section.
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingsSectionHeading(l10n.settingsAppearanceSection),
        SettingChoiceTile<ThemePreference>(
          settingKey: SettingKey.themePreference,
          provider: themePreferenceSettingProvider,
          title: l10n.settingsThemeTitle,
          options: ThemePreference.values,
          label: (value) => switch (value) {
            ThemePreference.system => l10n.settingsThemeSystem,
            ThemePreference.light => l10n.settingsThemeLight,
            ThemePreference.dark => l10n.settingsThemeDark,
          },
        ),
        SettingChoiceTile<LanguagePreference>(
          settingKey: SettingKey.languagePreference,
          provider: languagePreferenceSettingProvider,
          title: l10n.settingsLanguageTitle,
          options: LanguagePreference.values,
          label: (value) => switch (value) {
            LanguagePreference.system => l10n.settingsLanguageSystem,
            LanguagePreference.en => l10n.settingsLanguageEnglish,
            LanguagePreference.es => l10n.settingsLanguageSpanish,
          },
        ),
      ],
    );
  }
}
