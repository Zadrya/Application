// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

/// The scaffold around the five tabs: the current branch above a bottom
/// navigation bar.
///
/// Each destination has its localized label (also its screen reader label and
/// tooltip), and the selected one has a filled icon and an indicator besides
/// its color, so color is never the only cue. Destinations are at least 48 dp
/// in both directions.
///
/// System Back on the root of any tab but Journal shows Journal, the start
/// destination, instead of leaving the app; Back on Journal leaves it (ADR
/// 0030). Back on a page inside a tab is handled first by that tab's own
/// navigator, so this only applies once the tab is at its root.
class AppShell extends StatelessWidget {
  /// Creates the shell around [navigationShell].
  const new({required this.navigationShell, super.key});

  /// The branches and their state, from the StatefulShellRoute.
  final StatefulNavigationShell navigationShell;

  /// The index of the Journal branch, the start destination: the position of
  /// `JournalBranch` in the branches of `AppShellRoute` in `routes.dart`, and
  /// of its destination below. Change them together.
  static const journalBranchIndex = 0;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final onJournal = navigationShell.currentIndex == journalBranchIndex;
    return PopScope(
      canPop: onJournal,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) navigationShell.goBranch(journalBranchIndex);
      },
      child: Scaffold(
        body: navigationShell,
        bottomNavigationBar: Semantics(
          container: true,
          explicitChildNodes: true,
          label: l10n.mainNavigationLabel,
          child: NavigationBar(
            selectedIndex: navigationShell.currentIndex,
            onDestinationSelected: navigationShell.goBranch,
            destinations: [
              NavigationDestination(
                icon: const Icon(Icons.event_note_outlined),
                selectedIcon: const Icon(Icons.event_note),
                label: l10n.journalTab,
              ),
              NavigationDestination(
                icon: const Icon(Icons.science_outlined),
                selectedIcon: const Icon(Icons.science),
                label: l10n.substancesTab,
              ),
              NavigationDestination(
                icon: const Icon(Icons.insert_chart_outlined),
                selectedIcon: const Icon(Icons.insert_chart),
                label: l10n.statsTab,
              ),
              NavigationDestination(
                icon: const Icon(Icons.menu_book_outlined),
                selectedIcon: const Icon(Icons.menu_book),
                label: l10n.guidesTab,
              ),
              NavigationDestination(
                icon: const Icon(Icons.settings_outlined),
                selectedIcon: const Icon(Icons.settings),
                label: l10n.settingsTab,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
