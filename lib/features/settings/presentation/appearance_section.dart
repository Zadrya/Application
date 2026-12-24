// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/features/settings/application/app_icon_setting.dart';
import 'package:zadrya/features/settings/application/settings_providers.dart';
import 'package:zadrya/features/settings/presentation/settings_widgets.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

/// The "Appearance" section of Settings: the theme, the language and
/// the icon of the app (docs/adr/0029-settings-screen.md).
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
        const _AppIconTile(),
      ],
    );
  }
}

/// The icon of the app (docs/adr/0059-app-icons.md, "Choosing an icon"). Not a
/// stored setting: it shows what the system reports, and nothing while that is
/// not known yet or where the system cannot change it.
class _AppIconTile extends ConsumerWidget {
  const new();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(appIconInUseProvider);
    final icon = state.hasError ? null : state.value;
    if (icon == null && !state.hasError) return const SizedBox.shrink();
    return MergeSemantics(
      child: ListTile(
        enabled: icon != null,
        title: Text(l10n.settingsAppIconTitle),
        subtitle: icon == null
            ? SettingsStatusLine(text: l10n.settingsAppIconReadFailed)
            : Text(_label(l10n, icon)),
        trailing: icon == null ? null : _AppIconPicture(icon),
        onTap: icon == null ? null : () => _choose(context, ref, icon),
      ),
    );
  }

  static String _label(AppLocalizations l10n, AppIcon icon) => switch (icon) {
    AppIcon.main => l10n.settingsAppIconMain,
    AppIcon.light => l10n.settingsAppIconLight,
    AppIcon.blue => l10n.settingsAppIconBlue,
    AppIcon.gold => l10n.settingsAppIconGold,
  };

  Future<void> _choose(
    BuildContext context,
    WidgetRef ref,
    AppIcon inUse,
  ) async {
    final l10n = AppLocalizations.of(context);
    final chosen = await showDialog<AppIcon>(
      context: context,
      builder: (context) => SettingChoiceDialog<AppIcon>(
        title: l10n.settingsAppIconTitle,
        note: defaultTargetPlatform == TargetPlatform.android
            ? l10n.settingsAppIconAndroidNote
            : null,
        options: AppIcon.values,
        selected: inUse,
        label: (icon) => _label(l10n, icon),
        picture: _AppIconPicture.new,
      ),
    );
    // iOS shows its alert also for the icon already in use.
    if (chosen == null || chosen == inUse || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    if (!await ref.read(appIconInUseProvider.notifier).choose(chosen)) {
      messenger.showSnackBar(
        SnackBar(content: Text(l10n.settingsAppIconRefused)),
      );
    }
  }
}

/// The picture of [icon]. Its name is always next to it, so a screen reader
/// only says that.
class _AppIconPicture extends StatelessWidget {
  const new(this.icon);

  final AppIcon icon;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: DecoratedBox(
      // The light and the night icon would melt into the background.
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Theme.of(context).colorScheme.outline),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Image.asset(icon.picture, width: 48, height: 48),
      ),
    ),
  );
}
