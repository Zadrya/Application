// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/platform/notification_history.dart';
import 'package:zadrya/features/settings/application/settings_providers.dart';
import 'package:zadrya/features/settings/presentation/settings_widgets.dart';
import 'package:zadrya/features/surfaces/application/live_display_controller.dart';
import 'package:zadrya/features/surfaces/application/live_display_question.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

/// The "Lock Screen visibility" section of Settings: whether substance
/// names are hidden outside the app
/// (docs/adr/0052-substance-names-outside-the-app.md), and, where the phone can
/// have one, whether there is a live display (docs/adr/0062-live-display.md).
class LockScreenSettingsSection extends ConsumerWidget {
  /// Creates the section.
  const new({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final wanted = ref.watch(liveDisplayWantedSettingProvider);
    final isWanted = !wanted.hasError && (wanted.value?.value ?? false);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingsSectionHeading(l10n.settingsLockScreenSection),
        SettingSwitchTile(
          settingKey: SettingKey.hideSubstanceNames,
          provider: hideSubstanceNamesSettingProvider,
          title: l10n.settingsHideNamesTitle,
          subtitle: l10n.settingsHideNamesSubtitle,
          // Names are hidden until the choice is known (ADR 0052).
          whenUnknown: (
            value: true,
            invalid: l10n.settingsHideNamesInvalid,
            readFailed: l10n.settingsHideNamesReadFailed,
          ),
        ),
        if (ref.watch(notificationHistoryStaysProvider).value ?? false)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text(
              l10n.notificationHistoryNote,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        if (ref.watch(liveDisplayOfferedProvider)) ...[
          SettingSwitchTile(
            settingKey: SettingKey.liveDisplayWanted,
            provider: liveDisplayWantedSettingProvider,
            title: l10n.settingsLiveDisplayTitle,
            subtitle: l10n.settingsLiveDisplaySubtitle,
            // Only a stored yes shows one (ADR 0062).
            whenUnknown: (
              value: false,
              invalid: l10n.settingsLiveDisplayInvalid,
              readFailed: l10n.settingsLiveDisplayReadFailed,
            ),
          ),
          // Not while it is off: the system may only not have asked yet.
          if (isWanted &&
              ref.watch(liveDisplayControllerProvider) ==
                  LiveDisplayState.notAllowed)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: SettingsStatusLine(
                text: l10n.settingsLiveDisplayNotAllowed,
                icon: Icons.info_outline,
              ),
            ),
        ],
      ],
    );
  }
}
