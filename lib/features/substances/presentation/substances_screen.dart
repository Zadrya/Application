// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/widgets/placeholder_screen.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

/// The root screen of the Substances tab, a placeholder until its feature
/// lands.
class SubstancesScreen extends StatelessWidget {
  /// Creates the screen.
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    return PlaceholderScreen(title: AppLocalizations.of(context).substancesTab);
  }
}
