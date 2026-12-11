// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/widgets/placeholder_screen.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

/// The root screen of the Journal tab: a placeholder until the journal list
/// lands, with the "+" button that logs an ingestion (UC-02) and a button
/// that opens the calendar (UC-07).
class JournalScreen extends StatelessWidget {
  /// Creates the screen; [onLog] opens the logging form and
  /// [onOpenCalendar] the calendar.
  const new({required this.onLog, required this.onOpenCalendar, super.key});

  /// Opens the form that logs an ingestion.
  final VoidCallback onLog;

  /// Opens the calendar.
  final VoidCallback onOpenCalendar;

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
      actions: [
        IconButton(
          tooltip: l10n.calendarOpen,
          icon: const Icon(Icons.calendar_month_outlined),
          onPressed: onOpenCalendar,
        ),
      ],
    );
  }
}
