// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/app_version.dart';
import 'package:zadrya/features/onboarding/presentation/wipe_screen.dart';
import 'package:zadrya/features/settings/application/settings_providers.dart';
import 'package:zadrya/features/settings/domain/grouping_window_choices.dart';
import 'package:zadrya/features/settings/presentation/dataset_section.dart';
import 'package:zadrya/features/settings/presentation/settings_widgets.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

/// The root of the Settings tab, in sections: appearance, journal, Lock
/// Screen visibility (ADR 0052), data, substance data (ADR 0046) and about
/// (docs/SPEC.md, "MVP functional scope": Settings;
/// docs/adr/0029-settings-screen.md).
class SettingsScreen extends StatelessWidget {
  /// Creates the screen.
  const new({super.key});

  /// The location of the custom units screen, under this tab.
  static const customUnitsLocation = '/settings/custom-units';

  /// The location of the export screen (UC-11), under this tab.
  static const exportLocation = '/settings/export';

  /// The location of the import screen (UC-12), under this tab.
  static const importLocation = '/settings/import';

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
            SettingsSectionHeading(l10n.settingsJournalSection),
            SettingChoiceTile<Duration>(
              settingKey: SettingKey.groupingWindow,
              provider: groupingWindowSettingProvider,
              title: l10n.settingsGroupingWindowTitle,
              note: l10n.settingsGroupingWindowNote,
              optionsFor: groupingWindowOptions,
              label: (window) => groupingWindowLabel(l10n, window),
            ),
            ListTile(
              title: Text(l10n.settingsCustomUnitsTitle),
              subtitle: Text(l10n.settingsCustomUnitsSubtitle),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.go(customUnitsLocation),
            ),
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
            SettingsSectionHeading(l10n.settingsDataSection),
            ListTile(
              title: Text(l10n.settingsExport),
              subtitle: Text(l10n.exportSubtitle),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.go(exportLocation),
            ),
            ListTile(
              title: Text(l10n.settingsImport),
              subtitle: Text(l10n.importSubtitle),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.go(importLocation),
            ),
            ListTile(
              title: Text(l10n.settingsWipe),
              subtitle: Text(l10n.wipeSubtitle),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => unawaited(
                openWipeScreen(
                  context,
                  onExport: () => context.go(exportLocation),
                ),
              ),
            ),
            const DatasetSettingsSection(),
            SettingsSectionHeading(l10n.settingsAboutSection),
            const _AboutSection(),
          ],
        ),
      ),
    );
  }
}

/// [window] as words: whole hours, minutes under an hour, or both.
String groupingWindowLabel(AppLocalizations l10n, Duration window) {
  final hours = window.inHours;
  final minutes = window.inMinutes % 60;
  if (minutes == 0) return l10n.settingsHours(hours);
  if (hours == 0) return l10n.settingsMinutes(minutes);
  return l10n.settingsHoursMinutes(hours, minutes);
}

class _AboutSection extends StatelessWidget {
  const new();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _AboutEntry(
          icon: Icons.health_and_safety_outlined,
          title: l10n.harmReductionNoticeTitle,
          body: l10n.harmReductionNoticeBody,
        ),
        _AboutEntry(
          icon: Icons.lock_outline,
          title: l10n.settingsPrivacyTitle,
          body: l10n.settingsPrivacyBody,
        ),
        _AboutEntry(
          icon: Icons.info_outline,
          title: l10n.settingsVersion(appVersion),
          body: l10n.settingsAppLicense,
        ),
        _AboutEntry(
          icon: Icons.menu_book_outlined,
          title: l10n.settingsDatasetTitle,
          body: l10n.settingsDatasetAttribution,
        ),
        // The section is one child of the settings list: without its own
        // semantics node, this button would contain the entries above.
        MergeSemantics(
          child: ListTile(
            leading: const Icon(Icons.description_outlined),
            title: Text(l10n.settingsLicensesTitle),
            subtitle: Text(l10n.settingsLicensesSubtitle),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => showLicensePage(
              context: context,
              applicationName: l10n.appTitle,
              applicationVersion: appVersion,
              applicationLegalese: [
                l10n.settingsAppLicense,
                l10n.settingsDatasetAttribution,
              ].join('\n\n'),
            ),
          ),
        ),
      ],
    );
  }
}

/// A fixed entry: a heading and its text, read together.
class _AboutEntry extends StatelessWidget {
  const new({required this.icon, required this.title, required this.body});

  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ExcludeSemantics(
              child: Icon(icon, color: theme.colorScheme.onSurfaceVariant),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: theme.textTheme.titleMedium),
                  const SizedBox(height: 4),
                  Text(
                    body,
                    style: theme.textTheme.bodyMedium!.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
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
