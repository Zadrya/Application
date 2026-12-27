// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/features/journal/application/journal_providers.dart';
import 'package:zadrya/features/journal/domain/models/custom_substance.dart';
import 'package:zadrya/features/journal/presentation/own_substance_form.dart';
import 'package:zadrya/features/settings/presentation/settings_widgets.dart';
import 'package:zadrya/features/substances/application/substance_catalog.dart';
import 'package:zadrya/features/substances/domain/catalog/catalog_search.dart';
import 'package:zadrya/features/substances/presentation/substance_widgets.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

/// The root screen of the Substances tab: the whole catalog, with an
/// accent- and typo-tolerant search and a class filter (docs/SPEC.md,
/// Substances; UC-05), under the substances the user added
/// (docs/adr/0067-own-substances.md).
///
/// Navigation is passed in: the routes sit above the features (ADR 0008).
class SubstancesScreen extends ConsumerStatefulWidget {
  /// Creates the screen.
  const new({
    this.onOpenSubstance,
    this.onOpenOwn,
    this.onAddOwn,
    this.onOpenChecker,
    super.key,
  });

  /// Opens the page of the substance with this canonical name.
  final void Function(String name)? onOpenSubstance;

  /// Opens the page of the user's own substance with this id.
  final void Function(String id)? onOpenOwn;

  /// Opens the form for a new substance of the user's own with this name.
  final void Function(String name)? onAddOwn;

  /// Opens the interaction checker.
  final VoidCallback? onOpenChecker;

  @override
  ConsumerState<SubstancesScreen> createState() => _SubstancesScreenState();
}

class _SubstancesScreenState extends ConsumerState<SubstancesScreen> {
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
      body: SafeArea(
        child: Column(
          children: [
            Expanded(child: CatalogLoader(builder: _list)),
            if (widget.onAddOwn case final onAddOwn?) ...[
              const Divider(height: 1),
              AddOwnSubstanceButton(query: _query.text, onPressed: onAddOwn),
            ],
          ],
        ),
      ),
    );
  }

  Widget _list(BuildContext context, SubstanceCatalog catalog) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final classes = catalog.search.classes;
    final selected = classes.contains(_class) ? _class : null;
    final ownRead = ref.watch(customSubstancesProvider);
    // Nobody knows the class of the user's own.
    final readable = ownRead.hasError || selected != null
        ? const <CustomSubstance>[]
        : ownRead.value?.items ?? const <CustomSubstance>[];
    final matches = searchSubstances(
      _query.text,
      catalog: catalog.search,
      own: readable,
      nameOf: (s) => s.name,
      psychoactiveClass: selected,
    );
    final own = [...matches.exactOwn, ...matches.own];
    final skipped = ownRead.value?.problems.length ?? 0;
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
            l10n.substancesResultCount(
              matches.exactCatalog.length + own.length + matches.catalog.length,
            ),
            style: theme.textTheme.labelLarge!.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ),
      if (ownRead.hasError || skipped > 0)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: SettingsStatusLine(
            text: ownRead.hasError
                ? l10n.ownSubstancesUnreadable
                : l10n.ownSubstancesSkipped(skipped),
          ),
        ),
      if (matches.isEmpty)
        Padding(
          padding: const EdgeInsets.all(16),
          child: NoteText(l10n.substancesNoResults),
        ),
      for (final match in matches.exactCatalog) _catalogTile(l10n, match),
      for (final substance in own)
        ListTile(
          title: Text(substance.name),
          subtitle: Text(l10n.ownSubstanceSubtitle),
          trailing: const Icon(Icons.chevron_right),
          onTap: widget.onOpenOwn == null
              ? null
              : () => widget.onOpenOwn!(substance.id),
        ),
    ];
    return ListView.builder(
      itemCount: header.length + matches.catalog.length,
      itemBuilder: (context, index) => index < header.length
          ? header[index]
          : _catalogTile(l10n, matches.catalog[index - header.length]),
    );
  }

  Widget _catalogTile(AppLocalizations l10n, CatalogMatch match) {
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
  }
}
