// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/platform/external_link.dart';
import 'package:zadrya/core/theme/figure_styles.dart';
import 'package:zadrya/features/dataset/domain/models/substance_dataset.dart';
import 'package:zadrya/features/substances/application/psychonautwiki_article.dart';
import 'package:zadrya/features/substances/application/substance_catalog.dart';
import 'package:zadrya/features/substances/domain/dose/dose_classification.dart';
import 'package:zadrya/features/substances/domain/dose/dose_table.dart';
import 'package:zadrya/features/substances/domain/interactions/interaction_index.dart';
import 'package:zadrya/features/substances/domain/interactions/substance_interactions.dart';
import 'package:zadrya/features/substances/presentation/duration_section.dart';
import 'package:zadrya/features/substances/presentation/substance_widgets.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

/// The page of one substance (docs/SPEC.md, Substances; UC-05): summary,
/// doses and durations per route, tolerance and cross-tolerance as the
/// dataset words them, interactions by severity, safer use tips, the
/// article link behind a notice, and the attribution.
class SubstanceScreen extends ConsumerStatefulWidget {
  /// Creates the page of the substance called [name].
  const new({
    required this.name,
    this.onOpenSubstance,
    this.onOpenChecker,
    this.color,
    super.key,
  });

  /// The canonical name.
  final String name;

  /// Opens the page of another substance.
  final void Function(String name)? onOpenSubstance;

  /// Opens the checker with this substance picked.
  final void Function(String name)? onOpenChecker;

  /// The setting of its color, which is the journal's.
  final Widget? color;

  @override
  ConsumerState<SubstanceScreen> createState() => _SubstanceScreenState();
}

class _SubstanceScreenState extends ConsumerState<SubstanceScreen> {
  AdministrationRoute? _route;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Semantics(header: true, child: Text(widget.name))),
      body: SafeArea(
        child: CatalogLoader(
          builder: (context, catalog) {
            final substance = catalog.substance(widget.name);
            if (substance == null) {
              return MessageBody(
                icon: Icons.search_off,
                text: l10n.substanceNotFound,
              );
            }
            return _page(context, catalog, substance);
          },
        ),
      ),
    );
  }

  Widget _page(
    BuildContext context,
    SubstanceCatalog catalog,
    Substance substance,
  ) {
    final l10n = AppLocalizations.of(context);
    final roas = substance.roas;
    final roa =
        roas.where((r) => r.route == _route).firstOrNull ?? roas.firstOrNull;
    final classes = [
      ...substance.classes.psychoactive.map(l10n.psychoactiveClassName),
      ...substance.classes.chemical,
    ];
    final article = psychonautWikiArticle(substance.url);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        if (substance.aliases.isNotEmpty)
          NoteText(l10n.substanceAliases(substance.aliases.join(', '))),
        if (classes.isNotEmpty) ...[
          const SizedBox(height: 4),
          NoteText(l10n.substanceClasses(classes.join(', '))),
        ],
        ?widget.color,
        SectionHeading(l10n.substanceSummaryHeading),
        if (substance.summary case final summary?)
          Text(summary)
        else
          NoteText(l10n.substanceNoSummary),
        const SizedBox(height: 12),
        const SafetyNotice(),
        SectionHeading(l10n.substanceRouteHeading),
        if (roa == null)
          NoteText(l10n.substanceNoRoutes)
        else ...[
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final r in roas)
                ChoiceChip(
                  label: Text(l10n.routeName(r.route.name)),
                  selected: r.route == roa.route,
                  onSelected: (_) => setState(() => _route = r.route),
                ),
            ],
          ),
          _DoseSection(roa: roa),
          if (substance.dosageRemark case final remark?) ...[
            const SizedBox(height: 8),
            NoteText(remark),
          ],
          DurationSection(
            key: ValueKey(roa.route),
            substanceName: substance.name,
            roa: roa,
          ),
        ],
        ..._tolerance(context, catalog, substance),
        ..._interactions(context, catalog, substance),
        SectionHeading(l10n.saferUseHeading),
        if (substance.saferUse case final tips?)
          for (final tip in tips)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: MergeSemantics(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const ExcludeSemantics(child: Text('•  ')),
                    Expanded(child: Text(tip)),
                  ],
                ),
              ),
            )
        else
          NoteText(l10n.saferUseNoData),
        const SizedBox(height: 24),
        if (widget.onOpenChecker != null)
          FilledButton.tonalIcon(
            icon: const Icon(Icons.compare_arrows),
            label: Text(l10n.substanceCheckWithOthers),
            onPressed: () => widget.onOpenChecker!(substance.name),
          ),
        if (article != null) ...[
          const SizedBox(height: 8),
          OutlinedButton.icon(
            icon: const Icon(Icons.open_in_new),
            label: Text(l10n.articleButton),
            onPressed: () => _openArticle(article),
          ),
        ],
        SectionHeading(l10n.attributionHeading),
        NoteText(
          l10n.attributionBody(
            '${catalog.dataset.datasetVersion}',
            substance.url,
          ),
        ),
        for (final source in catalog.dataset.attribution) ...[
          const SizedBox(height: 4),
          NoteText(
            l10n.attributionSource(source.name, source.license, source.url),
          ),
        ],
      ],
    );
  }

  List<Widget> _tolerance(
    BuildContext context,
    SubstanceCatalog catalog,
    Substance substance,
  ) {
    final l10n = AppLocalizations.of(context);
    final tolerance = substance.tolerance;
    final groups = {
      for (final g in catalog.dataset.crossToleranceGroups) g.id: g.name,
    };
    return [
      SectionHeading(l10n.toleranceHeading),
      if (tolerance == null)
        NoteText(l10n.toleranceNoData)
      else
        for (final (label, text) in [
          (l10n.toleranceFull, tolerance.full),
          (l10n.toleranceHalf, tolerance.half?.text),
          (l10n.toleranceZero, tolerance.zero?.text),
        ])
          if (text != null)
            MergeSemantics(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: Theme.of(context).textTheme.titleSmall),
                    Text(text),
                  ],
                ),
              ),
            ),
      SectionHeading(l10n.crossToleranceHeading),
      if (substance.crossTolerances.isEmpty)
        NoteText(l10n.crossToleranceNoData)
      else ...[
        NoteText(l10n.crossToleranceIntro),
        const SizedBox(height: 4),
        Text(
          substance.crossTolerances.map((id) => groups[id] ?? id).join(', '),
        ),
      ],
    ];
  }

  List<Widget> _interactions(
    BuildContext context,
    SubstanceCatalog catalog,
    Substance substance,
  ) {
    final l10n = AppLocalizations.of(context);
    final result = SubstanceInteractions.of(catalog.dataset, substance.name);
    return [
      SectionHeading(l10n.interactionsHeading),
      if (result.hasNoData) ...[
        Card(
          margin: EdgeInsets.zero,
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.block),
                const SizedBox(width: 12),
                Expanded(child: Text(l10n.interactionsNoData)),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
      ],
      for (final severity in InteractionSeverity.values.reversed)
        if (result.at(severity) case final reasons when reasons.isNotEmpty) ...[
          const SizedBox(height: 8),
          Semantics(
            header: true,
            child: Row(
              children: [
                LevelBadge(levelOfSeverity(severity)),
                const SizedBox(width: 8),
                Flexible(
                  child: NoteText(l10n.interactionsCount(reasons.length)),
                ),
              ],
            ),
          ),
          for (final reason in reasons)
            _InteractionTile(
              reason: reason,
              pageSubstance: substance.name,
              catalog: catalog,
              onOpenSubstance: widget.onOpenSubstance,
            ),
        ],
      const SizedBox(height: 8),
      NoteText(l10n.interactionsGapNote),
    ];
  }

  Future<void> _openArticle(Uri article) async {
    final l10n = AppLocalizations.of(context);
    final open = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.articleDialogTitle),
        content: SingleChildScrollView(
          child: Text(l10n.articleDialogBody('$article')),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.articleDialogCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.articleDialogOpen),
          ),
        ],
      ),
    );
    if (open != true || !mounted) return;
    final opener = ref.read(externalLinkOpenerProvider);
    var opened = false;
    try {
      opened = await opener(article);
    } on Object {
      // Any failure of the platform, an Error included, means the browser
      // did not open, and the user must be told so.
      opened = false;
    }
    if (!opened && mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(l10n.articleOpenFailed)));
    }
  }
}

/// The dose ranges of a route, one row per class, in tabular figures. A
/// missing boundary is shown as such, never guessed (ADR 0016).
class _DoseSection extends StatelessWidget {
  const new({required this.roa});

  final Roa roa;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final table = doseTable(roa.dose);
    final number = NumberFormat.decimalPattern(
      Localizations.localeOf(context).toLanguageTag(),
    );
    final figures = FigureStyles.of(context);
    final unit = roa.dose?.units ?? '';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeading(l10n.dosesHeading),
        switch (table.unavailable) {
          UnclassifiedReason.invalidDoseRanges => NoteText(l10n.dosesInvalid),
          null => const SizedBox.shrink(),
          _ => NoteText(l10n.dosesNoData),
        },
        for (final row in table.rows)
          MergeSemantics(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      row.lowest == row.highest
                          ? l10n.doseClassName(row.lowest.name)
                          : l10n.doseClassSpan(
                              row.lowest.name,
                              row.highest.name,
                            ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Text(
                      _range(l10n, number, unit, row),
                      textAlign: TextAlign.end,
                      style: figures.dose,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  static String _range(
    AppLocalizations l10n,
    NumberFormat number,
    String unit,
    DoseRow row,
  ) => switch ((row.from, row.to)) {
    (final from?, final to?) => l10n.doseRangeBetween(
      number.format(from),
      number.format(to),
      unit,
    ),
    (final from?, null) => l10n.doseRangeOrMore(number.format(from), unit),
    (null, final to?) => l10n.doseRangeUpTo(number.format(to), unit),
    // doseTable never makes a row open at both ends.
    (null, null) => throw StateError('a dose row without ends'),
  };
}

/// One interaction entry of the page.
class _InteractionTile extends StatelessWidget {
  const new({
    required this.reason,
    required this.pageSubstance,
    required this.catalog,
    required this.onOpenSubstance,
  });

  final InteractionReason reason;
  final String pageSubstance;
  final SubstanceCatalog catalog;
  final void Function(String name)? onOpenSubstance;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final own = reason.listedBy == pageSubstance;
    final groupName = switch (reason.target) {
      GroupTarget(:final groupId) => reason.group?.name ?? groupId,
      _ => null,
    };
    final (String title, String? subtitle, String? opens) = own
        ? switch (reason.target) {
            SubstanceTarget(:final name) => (name, null, name),
            GroupTarget() => (
              l10n.interactionGroupTarget(groupName!),
              l10n.interactionGroupMembers(
                reason.group?.members.length ?? 0,
                reason.group?.members.join(', ') ?? '',
              ),
              null,
            ),
            OtherTarget(:final name) => (
              name,
              l10n.interactionOtherTarget,
              null,
            ),
          }
        : (
            reason.listedBy,
            reason.target is GroupTarget
                ? l10n.interactionListedByGroup(
                    reason.listedBy,
                    groupName!,
                    pageSubstance,
                  )
                : l10n.interactionListedBy(reason.listedBy),
            reason.listedBy,
          );
    final canOpen =
        opens != null &&
        onOpenSubstance != null &&
        catalog.substance(opens) != null;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(title),
      subtitle: subtitle == null ? null : ExpandableText(subtitle),
      trailing: canOpen ? const Icon(Icons.chevron_right) : null,
      onTap: canOpen ? () => onOpenSubstance!(opens) : null,
    );
  }
}

/// The fixed notice next to the summary of every substance page (ADR
/// 0037): the summary is PsychonautWiki's text as written, and some
/// summaries call a substance safe, so the page says that nothing is known
/// to be safe. Framed by an outline and an icon, read as one sentence.
class SafetyNotice extends StatelessWidget {
  /// Creates the notice.
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return MergeSemantics(
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          border: Border.all(color: colors.outline),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ExcludeSemantics(
              child: Icon(Icons.info_outline, color: colors.onSurface),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                AppLocalizations.of(context).substanceSafetyNotice,
                style: theme.textTheme.bodyMedium,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
