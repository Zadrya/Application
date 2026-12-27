// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/widgets/leave_own_route.dart';
import 'package:zadrya/features/journal/application/journal_providers.dart';
import 'package:zadrya/features/journal/domain/models/custom_substance.dart';
import 'package:zadrya/features/journal/presentation/own_substance_form.dart';
import 'package:zadrya/features/journal/presentation/substance_color_tile.dart';
import 'package:zadrya/features/journal/presentation/substance_picker.dart';
import 'package:zadrya/features/substances/application/substance_catalog.dart';
import 'package:zadrya/features/substances/domain/interactions/interaction_index.dart';
import 'package:zadrya/features/substances/presentation/substance_widgets.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

/// The page of a substance of the user's own: its unit, description and
/// color, that there is no data about it, what the catalog lists for its name,
/// and the way to edit and delete it (docs/adr/0067-own-substances.md).
class OwnSubstanceScreen extends ConsumerStatefulWidget {
  /// Creates the page of the custom substance [id].
  const new({required this.id, this.onOpenCatalog, super.key});

  /// The custom substance.
  final String id;

  /// Opens the page of a catalog substance.
  final void Function(String name)? onOpenCatalog;

  @override
  ConsumerState<OwnSubstanceScreen> createState() => _OwnSubstanceScreenState();
}

class _OwnSubstanceScreenState extends ConsumerState<OwnSubstanceScreen>
    with LeaveOwnRoute<OwnSubstanceScreen> {
  bool _deleting = false;

  Future<void> _edit(CustomSubstance substance) => Navigator.of(context).push(
    MaterialPageRoute<LogSubstance>(
      builder: (_) => OwnSubstanceForm(editing: substance),
    ),
  );

  Future<void> _delete(CustomSubstance substance) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final repository = ref.read(customSubstanceRepositoryProvider);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Semantics(
          header: true,
          child: Text(l10n.ownSubstanceDeleteQuestion(substance.name)),
        ),
        content: Text(l10n.ownSubstanceDeleteBody),
        scrollable: true,
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.ownSubstanceDelete),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _deleting = true);
    try {
      await repository.deleteSubstance(substance.id);
      leaveOwnRoute();
    } on RecordNotFound {
      leaveOwnRoute(); // Already gone, which is what the user asked for.
    } on Object catch (error) {
      if (mounted) setState(() => _deleting = false);
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            error is CustomSubstanceInUse
                ? l10n.ownSubstanceInUse
                : l10n.ownSubstanceDeleteFailed,
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final own = ref.watch(customSubstancesProvider);
    final substance = own.hasError
        ? null
        : own.value?.items.where((s) => s.id == widget.id).firstOrNull;
    return Scaffold(
      appBar: AppBar(
        title: Semantics(
          header: true,
          child: Text(substance?.name ?? l10n.ownSubstanceNewTitle),
        ),
      ),
      body: SafeArea(
        child: own.hasError
            ? MessageBody(
                icon: Icons.error_outline,
                text: l10n.ownSubstancesUnreadable,
              )
            : !own.hasValue || _deleting
            ? const Center(child: CircularProgressIndicator())
            : substance == null
            ? MessageBody(
                icon: Icons.search_off,
                text: l10n.ownSubstanceNotFound,
              )
            : _page(context, substance),
      ),
    );
  }

  Widget _page(BuildContext context, CustomSubstance substance) {
    final l10n = AppLocalizations.of(context);
    final description = substance.description.trim();
    final use = ref.watch(customSubstanceUseProvider(substance.id));
    final counts = use.hasError ? null : use.value;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        NoteText(l10n.ownSubstanceCountedIn(substance.units)),
        const SizedBox(height: 12),
        if (description.isEmpty)
          NoteText(l10n.ownSubstanceNoDescription)
        else
          Text(description),
        const SizedBox(height: 8),
        SubstanceColorTile(substanceRef: substance.id),
        const SizedBox(height: 8),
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
                Expanded(child: Text(l10n.ownSubstanceNoData)),
              ],
            ),
          ),
        ),
        SectionHeading(l10n.interactionsHeading),
        CatalogLoader(
          builder: (context, catalog) => _Interactions(
            substance: substance,
            catalog: catalog,
            onOpenCatalog: widget.onOpenCatalog,
          ),
        ),
        const SizedBox(height: 24),
        FilledButton.tonalIcon(
          icon: const Icon(Icons.edit_outlined),
          label: Text(l10n.ownSubstanceEdit),
          onPressed: () => unawaited(_edit(substance)),
        ),
        const SizedBox(height: 8),
        if (counts == (ingestions: 0, units: 0))
          OutlinedButton.icon(
            icon: const Icon(Icons.delete_outline),
            label: Text(l10n.ownSubstanceDelete),
            onPressed: () => unawaited(_delete(substance)),
          )
        else if (counts != null) ...[
          NoteText(l10n.ownSubstanceUsedBy(counts.ingestions, counts.units)),
          const SizedBox(height: 4),
          NoteText(l10n.ownSubstanceInUse),
        ] else if (use.hasError)
          NoteText(l10n.ownSubstanceUseUnreadable),
      ],
    );
  }
}

/// What the check on logging finds for the name of [substance]: the catalog
/// substance it is checked as, or the ones that list it (ADR 0019).
class _Interactions extends StatelessWidget {
  const new({
    required this.substance,
    required this.catalog,
    required this.onOpenCatalog,
  });

  final CustomSubstance substance;
  final SubstanceCatalog catalog;
  final void Function(String name)? onOpenCatalog;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final index = InteractionIndex(
      catalog.dataset,
      customNames: {substance.id: substance.name},
    );
    final checkedAs = index.substance(substance.id);
    final listed = checkedAs == null
        ? index.listedWith(substance.id)
        : const <PairInteraction>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (checkedAs != null) ...[
          Text(l10n.ownSubstanceCheckedAs(checkedAs.name)),
          const SizedBox(height: 8),
          if (onOpenCatalog case final open?)
            OutlinedButton(
              onPressed: () => open(checkedAs.name),
              child: Text(l10n.ownSubstanceOpenCatalog(checkedAs.name)),
            ),
        ] else if (listed.isEmpty)
          Text(l10n.ownSubstanceNotListed),
        for (final severity in InteractionSeverity.values.reversed)
          if ([
                for (final pair in listed)
                  if (pair.level == levelOfSeverity(severity)) pair.second,
              ]
              case final names when names.isNotEmpty) ...[
            LevelBadge(levelOfSeverity(severity)),
            const SizedBox(height: 4),
            Text(l10n.ownSubstanceListedBy(names.join(', '))),
            const SizedBox(height: 12),
          ],
        const SizedBox(height: 8),
        NoteText(l10n.interactionsGapNote),
      ],
    );
  }
}
