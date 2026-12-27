// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/widgets/leave_own_route.dart';
import 'package:zadrya/features/dataset/domain/models/substance_dataset.dart';
import 'package:zadrya/features/journal/domain/models/custom_substance.dart';
import 'package:zadrya/features/journal/presentation/own_substance_form.dart';
import 'package:zadrya/features/substances/domain/catalog/catalog_search.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

/// A substance the logging form can log: one of the catalog, or one the
/// user created.
@immutable
final class LogSubstance {
  /// A catalog substance.
  new catalog(Substance this.catalog)
    : ref = catalog.name,
      name = catalog.name,
      custom = null;

  /// A custom substance.
  new custom(CustomSubstance this.custom)
    : ref = custom.id,
      name = custom.name,
      catalog = null;

  /// A substance an ingestion refers to that is neither in the catalog nor
  /// among the user's (a substance the dataset renamed or removed): its
  /// reference is its name, and it has no data.
  const new unlisted(this.ref) : name = ref, catalog = null, custom = null;

  /// The substance_ref stored in the ingestion.
  final String ref;

  /// The name shown.
  final String name;

  /// The catalog entry, for a catalog substance.
  final Substance? catalog;

  /// The custom substance, for one the user created.
  final CustomSubstance? custom;

  @override
  bool operator ==(Object other) => other is LogSubstance && other.ref == ref;

  @override
  int get hashCode => ref.hashCode;
}

/// Picks the substance to log: the ones the search names, recent ones, the
/// user's own, then the catalog, found by name or alias with the catalog's
/// search (docs/adr/0027-logging-an-ingestion.md, Substance picker). One that
/// is not there can be added, and is then the one picked
/// (docs/adr/0067-own-substances.md).
class SubstancePickerScreen extends StatefulWidget {
  /// Creates the picker.
  const new({
    required this.catalog,
    required this.custom,
    required this.recent,
    super.key,
  });

  /// The catalog substances.
  final List<Substance> catalog;

  /// The user's custom substances.
  final List<CustomSubstance> custom;

  /// Recently logged substances, most recent first.
  final List<LogSubstance> recent;

  @override
  State<SubstancePickerScreen> createState() => _SubstancePickerScreenState();
}

class _SubstancePickerScreenState extends State<SubstancePickerScreen>
    with LeaveOwnRoute<SubstancePickerScreen> {
  String _query = '';

  late final _search = CatalogSearch(widget.catalog);

  Future<void> _add(String name) async {
    final added = await addOwnSubstance(context, name);
    if (added != null) leaveOwnRoute(added);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final matches = searchSubstances(
      _query,
      catalog: _search,
      own: widget.custom,
      nameOf: (s) => s.name,
    );
    (LogSubstance, String?) own(CustomSubstance s) =>
        (LogSubstance.custom(s), l10n.ownSubstanceSubtitle);
    (LogSubstance, String?) listed(CatalogMatch match) => (
      LogSubstance.catalog(match.substance),
      match.matchedAlias == null
          ? null
          : l10n.substancesAliasMatch(match.matchedAlias!),
    );
    final custom = matches.own.map(own).toList();
    // The recent ones that match, the most recent first.
    final found = {
      for (final item in custom) item.$1: item,
      for (final match in matches.catalog)
        if (match.kind != MatchKind.typo || !matches.hidesTypos)
          LogSubstance.catalog(match.substance): listed(match),
    };
    final sections = [
      (
        l10n.logSubstanceExact,
        [...matches.exactCatalog.map(listed), ...matches.exactOwn.map(own)],
      ),
      (l10n.logSubstanceRecent, [for (final s in widget.recent) ?found[s]]),
      (l10n.logSubstanceCustom, custom),
      (l10n.logSubstanceCatalog, matches.catalog.map(listed).toList()),
    ];
    return Scaffold(
      appBar: AppBar(
        title: Semantics(header: true, child: Text(l10n.logSubstanceChoose)),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: CustomScrollView(
                slivers: [
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                    sliver: SliverToBoxAdapter(
                      child: TextField(
                        autofocus: true,
                        autocorrect: false,
                        decoration: InputDecoration(
                          labelText: l10n.logSubstanceSearch,
                          prefixIcon: const Icon(Icons.search),
                        ),
                        onChanged: (value) => setState(() => _query = value),
                      ),
                    ),
                  ),
                  if (matches.isEmpty)
                    SliverPadding(
                      padding: const EdgeInsets.all(16),
                      sliver: SliverToBoxAdapter(
                        child: Text(l10n.logSubstanceNoMatch),
                      ),
                    ),
                  for (final (title, items) in sections)
                    if (items.isNotEmpty) ...[
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                        sliver: SliverToBoxAdapter(
                          child: Semantics(
                            header: true,
                            child: Text(
                              title,
                              style: Theme.of(context).textTheme.titleSmall,
                            ),
                          ),
                        ),
                      ),
                      SliverList.builder(
                        itemCount: items.length,
                        itemBuilder: (context, index) {
                          final (item, subtitle) = items[index];
                          return ListTile(
                            minTileHeight: 48,
                            title: Text(item.name),
                            subtitle: subtitle == null ? null : Text(subtitle),
                            onTap: () => Navigator.of(context).pop(item),
                          );
                        },
                      ),
                    ],
                ],
              ),
            ),
            const Divider(height: 1),
            // Under the matches, whatever they are: the catalog comes first.
            AddOwnSubstanceButton(query: _query, onPressed: _add),
          ],
        ),
      ),
    );
  }
}
