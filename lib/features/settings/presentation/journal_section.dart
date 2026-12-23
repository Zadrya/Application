// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/features/settings/application/settings_providers.dart';
import 'package:zadrya/features/settings/domain/grouping_window_choices.dart';
import 'package:zadrya/features/settings/presentation/settings_widgets.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

/// The "Journal" section of Settings: the grouping window and the custom
/// units (docs/adr/0029-settings-screen.md).
class JournalSettingsSection extends StatelessWidget {
  /// Creates the section.
  const new({super.key});

  /// The location of the custom units screen, under this tab.
  static const customUnitsLocation = '/settings/custom-units';

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingsSectionHeading(l10n.settingsJournalSection),
        SettingChoiceTile<Duration>(
          settingKey: SettingKey.groupingWindow,
          provider: groupingWindowSettingProvider,
          title: l10n.settingsGroupingWindowTitle,
          note: l10n.settingsGroupingWindowNote,
          optionsFor: groupingWindowOptions,
          label: (window) => groupingWindowLabel(l10n, window),
        ),
        MergeSemantics(
          child: ListTile(
            title: Text(l10n.settingsCustomUnitsTitle),
            subtitle: Text(l10n.settingsCustomUnitsSubtitle),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.go(customUnitsLocation),
          ),
        ),
      ],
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
