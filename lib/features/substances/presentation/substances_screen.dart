// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:material_ui/material_ui.dart';
import 'package:zadrya/features/substances/application/substance_catalog.dart';
import 'package:zadrya/features/substances/presentation/substance_widgets.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

/// The root screen of the Substances tab: the whole catalog, with an
/// accent- and typo-tolerant search and a class filter (docs/SPEC.md,
/// Substances; UC-05).
///
/// Navigation is passed in: the routes sit above the features (ADR 0008).
class SubstancesScreen extends StatefulWidget {
  /// Creates the screen.
  const new({this.onOpenSubstance, this.onOpenChecker, super.key});

  /// Opens the page of the substance with this canonical name.
  final void Function(String name)? onOpenSubstance;

  /// Opens the interaction checker.
  final VoidCallback? onOpenChecker;

  @override
  State<SubstancesScreen> createState() => _SubstancesScreenState();
}

class _SubstancesScreenState extends State<SubstancesScreen> {
  final _query = TextEditingController();
  String? _class;

  @override
  void initState() {
    super.initState();
    _query.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Semantics(header: true, child: Text(l10n.substancesTab)),
        actions: [
          IconButton(
            icon: const Icon(Icons.compare_arrows),
            tooltip: l10n.substancesOpenChecker,
            onPressed: widget.onOpenChecker,
          ),
        ],
      ),
      body: SafeArea(child: CatalogLoader(builder: _list)),
    );
  }

  Widget _list(BuildContext context, SubstanceCatalog catalog) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final classes = catalog.search.classes;
    final selected = classes.contains(_class) ? _class : null;
    final results = catalog.search.search(
      _query.text,
      psychoactiveClass: selected,
    );
    final header = <Widget>[
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        child: TextField(
          controller: _query,
          textInputAction: TextInputAction.search,
          autocorrect: false,
          decoration: InputDecoration(
            labelText: l10n.substancesSearchLabel,
            hintText: l10n.substancesSearchHint,
            prefixIcon: const Icon(Icons.search),
            border: const OutlineInputBorder(),
            suffixIcon: _query.text.isEmpty
                ? null
                : IconButton(
                    icon: const Icon(Icons.clear),
                    tooltip: l10n.substancesClearSearch,
                    onPressed: _query.clear,
                  ),
          ),
        ),
      ),
      Semantics(
        container: true,
        explicitChildNodes: true,
        label: l10n.substancesClassFilterLabel,
        child: SizedBox(
          height: 56 * MediaQuery.textScalerOf(context).scale(1).clamp(1, 2),
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            children: [
              for (final value in [null, ...classes])
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Center(
                    child: ChoiceChip(
                      label: Text(
                        value == null
                            ? l10n.substancesAllClasses
                            : l10n.psychoactiveClassName(value),
                      ),
                      selected: value == selected,
                      onSelected: (_) => setState(() => _class = value),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
        child: Semantics(
          liveRegion: true,
          child: Text(
            l10n.substancesResultCount(results.length),
            style: theme.textTheme.labelLarge!.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ),
      if (results.isEmpty)
        Padding(
          padding: const EdgeInsets.all(16),
          child: NoteText(l10n.substancesNoResults),
        ),
    ];
    return ListView.builder(
      itemCount: header.length + results.length,
      itemBuilder: (context, index) {
        if (index < header.length) return header[index];
        final match = results[index - header.length];
        final substance = match.substance;
        final alias = match.matchedAlias;
        final classNames = substance.classes.psychoactive
            .map(l10n.psychoactiveClassName)
            .join(', ');
        final subtitle = alias != null
            ? l10n.substancesAliasMatch(alias)
            : classNames;
        return ListTile(
          title: Text(substance.name),
          subtitle: subtitle.isEmpty ? null : Text(subtitle),
          trailing: const Icon(Icons.chevron_right),
          onTap: widget.onOpenSubstance == null
              ? null
              : () => widget.onOpenSubstance!(substance.name),
        );
      },
    );
  }
}
