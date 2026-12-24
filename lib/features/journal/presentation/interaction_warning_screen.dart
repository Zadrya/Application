// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:material_ui/material_ui.dart';
import 'package:zadrya/features/dataset/domain/models/substance_dataset.dart';
import 'package:zadrya/features/journal/presentation/log_labels.dart';
import 'package:zadrya/features/substances/domain/interactions/interaction_index.dart';
import 'package:zadrya/features/substances/domain/interactions/logging_check.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

/// Shows the [InteractionWarningScreen] of [check] and returns whether to log.
///
/// Over everything, on the root navigator: a link waits until it closes, so
/// nothing hides a safety warning (docs/adr/0056-deep-links.md).
Future<bool> showInteractionWarning(
  BuildContext context, {
  required LoggingCheck check,
  required String Function(String ref) nameOf,
}) async =>
    await Navigator.of(context, rootNavigator: true).push<bool>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => InteractionWarningScreen(check: check, nameOf: nameOf),
      ),
    ) ??
    false;

/// The interaction warning of UC-02, shown before an ingestion is saved
/// when other substances are in the interaction window (ADR 0019,
/// docs/adr/0027-logging-an-ingestion.md). It pops true to log, false or
/// nothing to go back. A dangerous combination needs an explicit
/// confirmation first.
class InteractionWarningScreen extends StatefulWidget {
  /// Creates the screen for [check]; [nameOf] names a substance_ref.
  const new({required this.check, required this.nameOf, super.key});

  /// The check of the substance being logged.
  final LoggingCheck check;

  /// The name shown for a substance_ref (a custom substance's name).
  final String Function(String ref) nameOf;

  @override
  State<InteractionWarningScreen> createState() =>
      _InteractionWarningScreenState();
}

class _InteractionWarningScreenState extends State<InteractionWarningScreen> {
  bool _confirmed = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final dangerous = widget.check.requiresConfirmation;
    final canLog = !dangerous || _confirmed;
    return Scaffold(
      appBar: AppBar(
        title: Semantics(header: true, child: Text(l10n.logWarningTitle)),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(l10n.logWarningIntro, style: theme.textTheme.bodyLarge),
            const SizedBox(height: 8),
            for (final entry in widget.check.entries)
              _EntryCard(entry: entry, nameOf: widget.nameOf),
            if (dangerous) ...[
              const SizedBox(height: 8),
              CheckboxListTile(
                value: _confirmed,
                onChanged: (value) =>
                    setState(() => _confirmed = value ?? false),
                title: Text(l10n.logConfirmDangerous),
                controlAffinity: ListTileControlAffinity.leading,
                contentPadding: EdgeInsets.zero,
              ),
            ],
            const SizedBox(height: 16),
            Wrap(
              alignment: WrapAlignment.end,
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  child: Text(l10n.logBack),
                ),
                FilledButton(
                  onPressed: canLog
                      ? () => Navigator.of(context).pop(true)
                      : null,
                  child: Text(dangerous ? l10n.logLogAnyway : l10n.logContinue),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _EntryCard extends StatelessWidget {
  const new({required this.entry, required this.nameOf});

  final WindowEntry entry;
  final String Function(String ref) nameOf;

  String _severity(AppLocalizations l10n, InteractionSeverity severity) =>
      l10n.logSeverity(severity.name);

  String _reason(AppLocalizations l10n, InteractionReason reason) {
    final pair = entry.interaction;
    final listedBy = nameOf(reason.listedBy);
    final severity = _severity(l10n, reason.severity);
    final other = nameOf(
      reason.listedBy == pair.first ? pair.second : pair.first,
    );
    return switch (reason.target) {
      GroupTarget() => l10n.logReasonGroup(
        listedBy,
        reason.group?.name ?? (reason.target as GroupTarget).groupId,
        severity,
        other,
      ),
      SubstanceTarget(:final name) || OtherTarget(:final name) =>
        l10n.logReasonSubstance(listedBy, name, severity),
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final pair = entry.interaction;
    final level = pair.level;
    final (background, foreground) = switch (level) {
      InteractionLevel.dangerous => (
        scheme.errorContainer,
        scheme.onErrorContainer,
      ),
      InteractionLevel.unsafe => (
        scheme.tertiaryContainer,
        scheme.onTertiaryContainer,
      ),
      _ => (scheme.surfaceContainerHigh, scheme.onSurface),
    };
    final body = theme.textTheme.bodyMedium!.copyWith(color: foreground);
    return Card(
      color: background,
      margin: const EdgeInsets.symmetric(vertical: 6),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              header: true,
              child: Text(
                nameOf(pair.second),
                style: theme.textTheme.titleMedium!.copyWith(color: foreground),
              ),
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                Icon(interactionLevelIcon(level), color: foreground),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    interactionLevelLabel(l10n, level),
                    style: theme.textTheme.titleSmall!.copyWith(
                      color: foreground,
                    ),
                  ),
                ),
              ],
            ),
            if (level == InteractionLevel.noneKnown ||
                level == InteractionLevel.noData) ...[
              const SizedBox(height: 4),
              Text(l10n.logNoneKnownNote, style: body),
            ],
            for (final reason in pair.reasons) ...[
              const SizedBox(height: 4),
              Text(_reason(l10n, reason), style: body),
            ],
            for (final ref in pair.missingData) ...[
              const SizedBox(height: 4),
              Text(l10n.logMissingData(nameOf(ref)), style: body),
            ],
            const SizedBox(height: 4),
            Text(
              entry.stillActive
                  ? l10n.logStillActive
                  : entry.onlyFollows
                  ? l10n.logOnlyFollows
                  : l10n.logWithinWindow,
              style: body,
            ),
          ],
        ),
      ),
    );
  }
}
