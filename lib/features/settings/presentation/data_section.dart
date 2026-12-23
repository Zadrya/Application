// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/features/onboarding/presentation/wipe_screen.dart';
import 'package:zadrya/features/settings/presentation/settings_widgets.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

/// The "Your data" section of Settings: export, import and wipe.
class DataSettingsSection extends StatelessWidget {
  /// Creates the section.
  const new({super.key});

  /// The location of the export screen (UC-11), under this tab.
  static const exportLocation = '/settings/export';

  /// The location of the import screen (UC-12), under this tab.
  static const importLocation = '/settings/import';

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingsSectionHeading(l10n.settingsDataSection),
        MergeSemantics(
          child: ListTile(
            title: Text(l10n.settingsExport),
            subtitle: Text(l10n.exportSubtitle),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.go(exportLocation),
          ),
        ),
        MergeSemantics(
          child: ListTile(
            title: Text(l10n.settingsImport),
            subtitle: Text(l10n.importSubtitle),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.go(importLocation),
          ),
        ),
        MergeSemantics(
          child: ListTile(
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
        ),
      ],
    );
  }
}
