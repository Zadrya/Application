// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/widgets/holds_tab.dart';
import 'package:zadrya/features/dataset/domain/models/substance_dataset.dart';
import 'package:zadrya/features/substances/application/substance_catalog.dart';
import 'package:zadrya/features/substances/domain/catalog/catalog_search.dart';
import 'package:zadrya/features/substances/domain/interactions/interaction_index.dart';
import 'package:zadrya/features/substances/domain/interactions/interaction_matrix.dart';
import 'package:zadrya/features/substances/presentation/substance_widgets.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

/// The manual interaction checker (docs/SPEC.md, UC-06): two or more
/// substances, from the catalog or typed, and the risk matrix with the
/// explanation of every pair (docs/adr/0019-interaction-engine.md, Matrix;
/// docs/adr/0025-catalog-search-and-substance-screens.md).
class InteractionCheckerScreen extends StatefulWidget {
  /// Creates the checker, with [initialSubstances] already picked.
  const new({this.initialSubstances = const [], super.key});

  /// Names picked when the screen opens, such as the `substance` query
  /// parameter of the route. A name the catalog has is picked as that
  /// substance; any other name is picked as a name outside the catalog, so
  /// an address can never make an unknown name look like a catalog entry.
  final List<String> initialSubstances;

  @override
  State<InteractionCheckerScreen> createState() =>
      _InteractionCheckerScreenState();
}

/// A picked substance: a catalog name, or a name typed by the user, which
/// is checked as a custom substance under the ref `custom-<n>`.
final class _Pick {
  const new({required this.ref, required this.label, required this.isCustom});

  final String ref;
  final String label;
  final bool isCustom;
}

/// How many catalog results the add field suggests.
const _suggestions = 5;

class _InteractionCheckerScreenState extends State<InteractionCheckerScreen>
    with HoldsTab<InteractionCheckerScreen> {
  final _query = TextEditingController();
  final List<_Pick> _picks = [];
  var _customCount = 0;

  /// Whether [InteractionCheckerScreen.initialSubstances] were picked; they
  /// wait for the catalog to know which are catalog substances.
  var _initialPicked = false;

  /// What the screen opened with, by reference: it is one tap away.
  Set<String> _initialRefs = const {};

  @override
  bool get holdsTab =>
      _query.text.trim().isNotEmpty ||
      _picks.any((pick) => !_initialRefs.contains(pick.ref));

  void _pickInitial(SubstanceCatalog catalog) {
    if (_initialPicked) return;
    _initialPicked = true;
    final custom = <String>{};
    for (final name in widget.initialSubstances) {
      if (catalog.substance(name) case final substance?) {
        if (_picks.every((p) => p.ref != substance.name)) {
          _picks.add(
            _Pick(ref: substance.name, label: substance.name, isCustom: false),
          );
        }
      } else if (foldForSearch(name).isNotEmpty &&
          custom.add(foldForSearch(name))) {
        _customCount++;
        _picks.add(
          _Pick(ref: 'custom-$_customCount', label: name, isCustom: true),
        );
      }
    }
    _initialRefs = {for (final pick in _picks) pick.ref};
  }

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

  void _add(_Pick pick) => setState(() {
    _picks.add(pick);
    _query.clear();
  });

  void _addCustom(String name) {
    _customCount++;
    _add(_Pick(ref: 'custom-$_customCount', label: name, isCustom: true));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Semantics(header: true, child: Text(l10n.checkerTitle)),
      ),
      body: SafeArea(
        child: CatalogLoader(
          builder: (context, catalog) {
            // Picking here, not in setState: it runs once, before the first
            // list that shows the picks is built.
            _pickInitial(catalog);
            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              children: [
                NoteText(l10n.checkerIntro),
                const SizedBox(height: 12),
                ..._picker(context, catalog),
                ..._result(context, catalog),
              ],
            );
          },
        ),
      ),
    );
  }

  List<Widget> _picker(BuildContext context, SubstanceCatalog catalog) {
    final l10n = AppLocalizations.of(context);
    final typed = _query.text.trim();
    final pickedRefs = {for (final p in _picks) p.ref};
    final pickedCustom = {
      for (final p in _picks)
        if (p.isCustom) foldForSearch(p.label),
    };
    final results = typed.isEmpty
        ? const <CatalogMatch>[]
        : catalog.search.search(typed).take(_suggestions).toList();
    final canAddCustom =
        typed.isNotEmpty &&
        foldForSearch(typed).isNotEmpty &&
        !pickedCustom.contains(foldForSearch(typed));
    return [
      TextField(
        controller: _query,
        autocorrect: false,
        decoration: InputDecoration(
          labelText: l10n.checkerAddLabel,
          hintText: l10n.substancesSearchHint,
          prefixIcon: const Icon(Icons.add),
          border: const OutlineInputBorder(),
        ),
        onSubmitted: (_) {
          final first = results
              .where((m) => !pickedRefs.contains(m.substance.name))
              .firstOrNull;
          if (first != null) {
            _add(
              _Pick(
                ref: first.substance.name,
                label: first.substance.name,
                isCustom: false,
              ),
            );
          } else if (canAddCustom) {
            _addCustom(typed);
          }
        },
      ),
      for (final match in results)
        _suggestion(
          context,
          match,
          picked: pickedRefs.contains(match.substance.name),
        ),
      if (canAddCustom)
        ListTile(
          leading: const Icon(Icons.edit_note),
          title: Text(l10n.checkerAddCustom(typed)),
          onTap: () => _addCustom(typed),
        ),
      if (_picks.isNotEmpty) ...[
        SectionHeading(l10n.checkerPicked),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final pick in _picks)
              InputChip(
                avatar: pick.isCustom ? const Icon(Icons.edit_note) : null,
                label: Text(
                  pick.isCustom
                      ? '${pick.label} (${l10n.checkerCustomTag})'
                      : pick.label,
                ),
                deleteButtonTooltipMessage: l10n.checkerRemove(pick.label),
                onDeleted: () => setState(() => _picks.remove(pick)),
              ),
          ],
        ),
      ],
    ];
  }

  Widget _suggestion(
    BuildContext context,
    CatalogMatch match, {
    required bool picked,
  }) {
    final l10n = AppLocalizations.of(context);
    final alias = match.matchedAlias;
    final name = match.substance.name;
    return ListTile(
      leading: const Icon(Icons.science_outlined),
      title: Text(name),
      subtitle: picked
          ? Text(l10n.checkerAlreadyPicked)
          : alias == null
          ? null
          : Text(l10n.substancesAliasMatch(alias)),
      enabled: !picked,
      onTap: () => _add(_Pick(ref: name, label: name, isCustom: false)),
    );
  }

  List<Widget> _result(BuildContext context, SubstanceCatalog catalog) {
    final l10n = AppLocalizations.of(context);
    if (_picks.length < 2) {
      return [const SizedBox(height: 16), NoteText(l10n.checkerNeedMore)];
    }
    final index = InteractionIndex(
      catalog.dataset,
      customNames: {
        for (final p in _picks)
          if (p.isCustom) p.ref: p.label,
      },
    );
    final matrix = InteractionMatrix.of(index, [for (final p in _picks) p.ref]);
    final labels = {for (final p in _picks) p.ref: p.label};
    String label(String ref) => labels[ref] ?? ref;
    final highest = matrix.highest;
    return [
      const SizedBox(height: 16),
      for (final MapEntry(key: merged, value: kept) in matrix.merged.entries)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: NoteText(l10n.checkerMerged(label(merged), label(kept))),
        ),
      if (highest == null)
        NoteText(l10n.checkerSingleLeft)
      else ...[
        SectionHeading(l10n.checkerMatrixHeading),
        Semantics(
          container: true,
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                l10n.checkerHighest(l10n.interactionLevel(highest.name)),
                style: Theme.of(context).textTheme.titleMedium,
              ),
              ExcludeSemantics(child: LevelBadge(highest)),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _Matrix(matrix: matrix, label: label),
        SectionHeading(l10n.checkerPairsHeading),
        for (final pair in matrix.pairs)
          _PairCard(pair: pair, index: index, label: label),
      ],
    ];
  }
}

/// The grid of every pair, or, when the grid is wider than the screen (many
/// picks, long names or large text), a list with one row per pair, so that
/// no pair is ever hidden past the edge. Each cell or row has an icon and a
/// label besides its color.
class _Matrix extends StatefulWidget {
  const new({required this.matrix, required this.label});

  final InteractionMatrix matrix;
  final String Function(String ref) label;

  @override
  State<_Matrix> createState() => _MatrixState();
}

class _MatrixState extends State<_Matrix> {
  final _scroll = ScrollController();

  /// Whether the grid fits the width; null until it has been laid out for
  /// [_measured].
  bool? _fits;

  /// What the grid was last measured for: the picks, the width, the text
  /// scale and the locale.
  Object? _measured;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final measuring = (
          widget.matrix.substances.map(widget.label).join('\u0000'),
          constraints.maxWidth,
          MediaQuery.textScalerOf(context),
          Localizations.localeOf(context),
        );
        if (measuring != _measured) {
          _measured = measuring;
          _fits = null;
          // The grid is laid out once, then kept only if nothing scrolls.
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted || !_scroll.hasClients) return;
            final fits = _scroll.position.maxScrollExtent <= 0;
            if (fits != _fits) setState(() => _fits = fits);
          });
        }
        return _fits == false ? _list(context) : _grid(context);
      },
    );
  }

  Widget _list(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final label = widget.label;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final pair in widget.matrix.pairs)
          Semantics(
            container: true,
            label: l10n.checkerMatrixCell(
              label(pair.first),
              label(pair.second),
              l10n.interactionLevel(pair.level.name),
            ),
            excludeSemantics: true,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    l10n.checkerPairTitle(
                      label(pair.first),
                      label(pair.second),
                    ),
                    style: Theme.of(context).textTheme.labelLarge,
                  ),
                  LevelBadge(pair.level),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _grid(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final matrix = widget.matrix;
    final label = widget.label;
    final refs = matrix.substances;
    final text = Theme.of(context).textTheme;
    Widget name(String ref) => Padding(
      padding: const EdgeInsets.all(6),
      child: ExcludeSemantics(child: Text(label(ref), style: text.labelLarge)),
    );
    return SingleChildScrollView(
      controller: _scroll,
      scrollDirection: Axis.horizontal,
      child: Table(
        defaultColumnWidth: const IntrinsicColumnWidth(),
        defaultVerticalAlignment: TableCellVerticalAlignment.middle,
        children: [
          TableRow(
            children: [const SizedBox.shrink(), for (final r in refs) name(r)],
          ),
          for (final row in refs)
            TableRow(
              children: [
                name(row),
                for (final column in refs)
                  if (row == column)
                    const SizedBox.shrink()
                  else
                    Padding(
                      padding: const EdgeInsets.all(4),
                      child: Builder(
                        builder: (context) {
                          final pair = matrix.pairOf(row, column);
                          return Semantics(
                            label: l10n.checkerMatrixCell(
                              label(row),
                              label(column),
                              l10n.interactionLevel(pair.level.name),
                            ),
                            excludeSemantics: true,
                            child: LevelBadge(pair.level),
                          );
                        },
                      ),
                    ),
              ],
            ),
        ],
      ),
    );
  }
}

/// One pair: its level, what it means, every reason, and the substances of
/// the pair without interaction data, shown even when a reason matched.
class _PairCard extends StatelessWidget {
  const new({required this.pair, required this.index, required this.label});

  final PairInteraction pair;
  final InteractionIndex index;
  final String Function(String ref) label;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    String reasonText(InteractionReason reason) {
      final severity = l10n.interactionLevel(reason.severity.name);
      // The member of a group is the side of the pair whose list it is not.
      final member = index.substance(pair.first)?.name == reason.listedBy
          ? label(pair.second)
          : label(pair.first);
      return switch (reason.target) {
        GroupTarget(:final groupId) => l10n.checkerReasonGroup(
          reason.listedBy,
          reason.group?.name ?? groupId,
          severity,
          member,
        ),
        SubstanceTarget(:final name) || OtherTarget(:final name) =>
          l10n.checkerReasonSubstance(reason.listedBy, name, severity),
      };
    }

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      color: theme.colorScheme.surfaceContainer,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              header: true,
              child: Text(
                l10n.checkerPairTitle(label(pair.first), label(pair.second)),
                style: theme.textTheme.titleMedium,
              ),
            ),
            const SizedBox(height: 8),
            LevelBadge(pair.level),
            const SizedBox(height: 8),
            Text(l10n.interactionLevelExplanation(pair.level.name)),
            for (final reason in pair.reasons) ...[
              const SizedBox(height: 6),
              Text(reasonText(reason)),
            ],
            for (final ref in pair.missingData) ...[
              const SizedBox(height: 6),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.block, size: 18),
                  const SizedBox(width: 6),
                  Expanded(child: Text(l10n.checkerMissingData(label(ref)))),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
