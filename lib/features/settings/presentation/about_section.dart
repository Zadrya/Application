// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/app_version.dart';
import 'package:zadrya/features/settings/presentation/settings_widgets.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

/// The "About" section of Settings: the legal notice, privacy, the version,
/// the attributions and the licenses (docs/adr/0029-settings-screen.md).
class AboutSettingsSection extends StatelessWidget {
  /// Creates the section.
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingsSectionHeading(l10n.settingsAboutSection),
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
