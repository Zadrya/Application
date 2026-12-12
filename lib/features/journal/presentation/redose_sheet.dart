// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:material_ui/material_ui.dart';
import 'package:zadrya/features/journal/domain/consumer_names.dart';
import 'package:zadrya/features/journal/domain/models/ingestion.dart';
import 'package:zadrya/features/journal/presentation/log_labels.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

/// Asks which redose to plan when the experience offers several
/// ([choices], from `redoseChoices`): one per substance and consumer
/// (docs/adr/0036-plan-redose.md, Plan). Returns the chosen ingestion, the
/// plan's template, or null when the sheet is dismissed.
Future<Ingestion?> showRedoseChoiceSheet(
  BuildContext context, {
  required List<Ingestion> choices,
  required String Function(String ref) nameOf,
  List<String> companions = const [],
}) => showModalBottomSheet<Ingestion>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  useSafeArea: true,
  builder: (_) => RedoseChoiceSheet(
    choices: choices,
    nameOf: nameOf,
    companions: companions,
  ),
);

/// The list of [showRedoseChoiceSheet].
class RedoseChoiceSheet extends StatelessWidget {
  /// Creates the sheet.
  const new({
    required this.choices,
    required this.nameOf,
    this.companions = const [],
    super.key,
  });

  /// The journal's companions list, whose spelling each choice's consumer
  /// is shown with (docs/adr/0038-consumer-names.md).
  final List<String> companions;

  /// One ingestion per substance and consumer.
  final List<Ingestion> choices;

  /// The name shown for a substance_ref.
  final String Function(String ref) nameOf;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      children: [
        Semantics(
          header: true,
          child: Text(
            l10n.redoseChooseTitle,
            style: theme.textTheme.titleLarge,
          ),
        ),
        const SizedBox(height: 8),
        for (final choice in choices)
          ListTile(
            contentPadding: EdgeInsets.zero,
            minTileHeight: 48,
            leading: const Icon(Icons.more_time),
            title: Text(nameOf(choice.substanceRef)),
            subtitle: Text(
              l10n.redoseChoiceDetail(switch (journalSpelling(
                companions,
                choice.consumerName,
              )) {
                null => l10n.experienceConsumerMe,
                final name => l10n.experienceConsumer(name),
              }, routeLabel(l10n, choice.route)),
            ),
            onTap: () => Navigator.of(context).pop(choice),
          ),
      ],
    );
  }
}
