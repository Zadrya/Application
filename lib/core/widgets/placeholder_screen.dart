// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:material_ui/material_ui.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

/// A tab whose features are not built yet: its localized title, announced as
/// a heading, and a short note that scrolls when the text is large.
class PlaceholderScreen extends StatelessWidget {
  /// Creates a placeholder with the localized [title].
  const new({
    required this.title,
    this.floatingActionButton,
    this.actions = const [],
    super.key,
  });

  /// The localized title of the tab.
  final String title;

  /// The tab's main action, if it already has one.
  final Widget? floatingActionButton;

  /// The app bar actions the tab already has.
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      floatingActionButton: floatingActionButton,
      appBar: AppBar(
        title: Semantics(header: true, child: Text(title)),
        actions: actions,
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Text(
              AppLocalizations.of(context).placeholderMessage,
              style: theme.textTheme.bodyLarge!.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
