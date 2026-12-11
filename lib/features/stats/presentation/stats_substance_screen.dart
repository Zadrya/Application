// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/theme/figure_styles.dart';
import 'package:zadrya/features/stats/application/stats_providers.dart';
import 'package:zadrya/features/stats/domain/dose_history.dart';
import 'package:zadrya/features/stats/presentation/stats_widgets.dart';
import 'package:zadrya/features/stats/presentation/tolerance_section.dart';
import 'package:zadrya/features/substances/presentation/substance_widgets.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

/// Opens the tolerance of a cross-tolerance class for a consumer.
typedef OpenToleranceClass = void Function(String groupId, String? consumer);

/// The history of one substance with the time between doses, and its
/// estimated tolerance, for one consumer (UC-08; docs/adr/0022-stats.md,
/// "History"; docs/adr/0020-tolerance-model.md).
class StatsSubstanceScreen extends StatelessWidget {
  /// Creates the screen of [substanceRef] for [consumer] (null is the
  /// user); [onOpenClass] opens one of its cross-tolerance classes.
  const new({
    required this.substanceRef,
    this.consumer,
    this.onOpenClass,
    super.key,
  });

  /// A canonical name or a custom substance id.
  final String substanceRef;

  /// The consumer, null for the user.
  final String? consumer;

  /// Opens a cross-tolerance class.
  final OpenToleranceClass? onOpenClass;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Consumer(
          builder: (context, ref, _) {
            final sources = ref.watch(statsSourcesProvider).value;
            return Semantics(
              header: true,
              child: Text(
                sources == null
                    ? l10n.statsTab
                    : substanceName(context, sources, substanceRef),
              ),
            );
          },
        ),
      ),
      body: SafeArea(
        child: StatsLoader(
          builder: (context, sources) {
            final history = historyNewestFirst(
              sources,
              substanceRef,
              consumer: consumer,
            );
            final unresolved = history
                .where((e) => !_zoneKnown(e.ingestion.zoneId))
                .length;
            final classes = crossToleranceClassesOf(sources, substanceRef);
            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              children: [
                if (consumer case final name?)
                  StatsNotice(l10n.statsConsumerNamed(name)),
                if (sources.problemCount > 0)
                  StatsNotice(
                    l10n.statsReadProblems(sources.problemCount),
                    icon: Icons.warning_amber,
                  ),
                ...zoneNotices(context, sources),
                if (unresolved > 0)
                  StatsNotice(
                    l10n.statsUnresolvedZoneTimes(unresolved),
                    icon: Icons.public_off,
                  ),
                SectionHeading(l10n.statsToleranceHeading),
                Consumer(
                  builder: (context, ref, _) {
                    final view = ref.watch(
                      statsToleranceViewProvider(
                        target: substanceRef,
                        isClass: false,
                        consumer: consumer,
                      ),
                    );
                    return view == null
                        ? const SizedBox.shrink()
                        : ToleranceSection(sources: sources, view: view);
                  },
                ),
                SectionHeading(l10n.statsToleranceClassesHeading),
                if (classes.isEmpty) NoteText(l10n.statsToleranceNoClasses),
                for (final group in classes)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(group.name),
                    trailing: onOpenClass == null
                        ? null
                        : const Icon(Icons.chevron_right),
                    onTap: onOpenClass == null
                        ? null
                        : () => onOpenClass!(group.id, consumer),
                  ),
                SectionHeading(l10n.statsHistoryHeading),
                NoteText(l10n.statsHistoryNote),
                if (history.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(l10n.statsHistoryEmpty),
                  ),
                for (final entry in history)
                  _HistoryTile(sources: sources, entry: entry),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _HistoryTile extends StatelessWidget {
  const new({required this.sources, required this.entry});

  final StatsSources sources;
  final DoseHistoryEntry entry;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final figures = FigureStyles.of(context);
    final ingestion = entry.ingestion;
    final customId = ingestion.customUnitId;
    final unit = customId == null
        ? ingestion.units
        : sources.customUnit(customId)?.name ?? l10n.statsCustomUnitMissing;
    final dose = ingestion.dose;
    final doseText = dose == null
        ? l10n.statsDoseUnknown
        : customId == null
        ? l10n.statsTotalAmount(formatAmount(context, dose), unit)
        : l10n.statsTotalCustomAmount(formatAmount(context, dose), unit);
    final since = entry.sincePrevious;
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              dateTimeText(context, ingestion.startAt, ingestion.zoneId),
              style: figures.time.copyWith(fontWeight: FontWeight.w600),
            ),
            Text(
              [
                if (ingestion.isEstimate && dose != null)
                  l10n.statsDoseEstimate(doseText)
                else
                  doseText,
                l10n.routeName(ingestion.route.name),
              ].join(', '),
              style: figures.dose,
            ),
            Text(
              since == null
                  ? l10n.statsFirstDose
                  : l10n.statsSincePrevious(durationText(context, since)),
              style: figures.time.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

bool _zoneKnown(String zoneId) => locateZone(zoneId) != null;
