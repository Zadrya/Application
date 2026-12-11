// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/widgets/placeholder_screen.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

/// The root screen of the Journal tab: a placeholder until the journal list
/// lands, with the "+" button that logs an ingestion (UC-02).
class JournalScreen extends StatelessWidget {
  /// Creates the screen; [onLog] opens the logging form.
  const new({required this.onLog, super.key});

  /// Opens the form that logs an ingestion.
  final VoidCallback onLog;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return PlaceholderScreen(
      title: l10n.journalTab,
      floatingActionButton: FloatingActionButton(
        tooltip: l10n.logIngestionTitle,
        onPressed: onLog,
        child: const Icon(Icons.add),
      ),
    );
  }
}
