// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/widgets/holds_tab.dart';
import 'package:zadrya/features/backup/presentation/onboarding_import_on_tabs.dart';
import 'package:zadrya/features/dataset/presentation/dataset_startup_check.dart';
import 'package:zadrya/features/onboarding/presentation/wipe_outcome.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';
import 'package:zadrya/navigation/app_link_on_tabs.dart';

/// The scaffold around the five tabs: the current branch above a bottom
/// navigation bar.
///
/// Each destination has its localized label (also its screen reader label and
/// tooltip), and the selected one has a filled icon and an indicator besides
/// its color, so color is never the only cue. Destinations are at least 48 dp
/// in both directions. A label stays on one line: when it does not fit at a
/// large text size it ends in an ellipsis, and screen readers and the
/// tooltip still give the whole label. This is accepted: at 200 % text
/// (labels grow only to 130 %, Material's cap) on a 320 dp phone, and even
/// at about 400 dp, the long Spanish labels "Sustancias" and "Estadísticas"
/// are cut short, rather than wrapping onto a second line.
///
/// System Back on the root of any tab but Journal shows Journal, the start
/// destination, instead of leaving the app; Back on Journal leaves it (ADR
/// 0030). Back on a page inside a tab is handled first by that tab's own
/// navigator, so this only applies once the tab is at its root.
///
/// A tap on the tab that is shown goes back to its first page (ADR 0008),
/// unless a [HoldsTab] page is open in it.
class AppShell extends StatelessWidget {
  /// Creates the shell around [navigationShell].
  const new({required this.navigationShell, super.key});

  /// The branches and their state, from the StatefulShellRoute.
  final StatefulNavigationShell navigationShell;

  /// The index of the Journal branch, the start destination: the position of
  /// `JournalBranch` in the branches of `AppShellRoute` in `routes.dart`, and
  /// of its destination below. Change them together.
  static const journalBranchIndex = 0;

  /// Shows the tab [index] as it was left, or its first page when it is the
  /// tab shown already.
  void _select(int index) {
    if (index != navigationShell.currentIndex) {
      return navigationShell.goBranch(index);
    }
    final navigator =
        navigationShell.route.branches[index].navigatorKey.currentState;
    if (navigator == null || HoldsTab.isHeld(navigator)) return;
    // Pages and sheets that the router does not know go first.
    navigator.popUntil((route) => route.settings is Page);
    navigationShell.goBranch(index, initialLocation: true);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final onJournal = navigationShell.currentIndex == journalBranchIndex;
    // The optional start-up dataset check runs once the tabs are on screen
    // (docs/adr/0046-dataset-update-flow.md).
    return WipeOutcomeOnTabs(
      child: OnboardingImportOnTabs(
        child: DatasetStartupCheck(
          child: AppLinkOnTabs(
            child: PopScope(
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
                    onDestinationSelected: _select,
                    destinations: [
                      for (final (icon, selectedIcon, label) in [
                        (
                          Icons.event_note_outlined,
                          Icons.event_note,
                          l10n.journalTab,
                        ),
                        (
                          Icons.science_outlined,
                          Icons.science,
                          l10n.substancesTab,
                        ),
                        (
                          Icons.insert_chart_outlined,
                          Icons.insert_chart,
                          l10n.statsTab,
                        ),
                        (
                          Icons.menu_book_outlined,
                          Icons.menu_book,
                          l10n.guidesTab,
                        ),
                        (
                          Icons.settings_outlined,
                          Icons.settings,
                          l10n.settingsTab,
                        ),
                      ])
                        DefaultTextStyle.merge(
                          maxLines: 1,
                          softWrap: false,
                          overflow: TextOverflow.ellipsis,
                          child: NavigationDestination(
                            icon: Icon(icon),
                            selectedIcon: Icon(selectedIcon),
                            label: label,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
