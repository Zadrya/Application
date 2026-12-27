// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:material_ui/material_ui.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:zadrya/core/theme/figure_styles.dart';
import 'package:zadrya/features/journal/domain/consumer_names.dart';
import 'package:zadrya/features/journal/domain/dose_totals.dart';
import 'package:zadrya/features/journal/domain/models/ingestion.dart';
import 'package:zadrya/features/journal/presentation/experience_dialogs.dart';
import 'package:zadrya/features/journal/presentation/log_labels.dart';
import 'package:zadrya/features/journal/presentation/system_clock_zone.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

/// A section heading.
class ExperienceSection extends StatelessWidget {
  /// Creates the heading.
  const new({required this.title, super.key});

  /// The heading.
  final String title;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 24, bottom: 4),
    child: Semantics(
      header: true,
      child: Text(title, style: Theme.of(context).textTheme.titleMedium),
    ),
  );
}

/// [value] in [units], or, with [customUnitId], that many of the custom unit
/// named [customUnitName]. A unit without a name was not found: it is said
/// so, never the count with [units], which would read as another dose
/// (docs/adr/0027-logging-an-ingestion.md).
String amountText(
  AppLocalizations l10n,
  double value, {
  required String units,
  required String? customUnitId,
  required String? customUnitName,
}) {
  final amount = formatDose(l10n, value);
  return customUnitId == null
      ? l10n.experienceDose(amount, units)
      : l10n.experienceCustomUnitDose(
          amount,
          customUnitName ?? l10n.statsCustomUnitMissing,
        );
}

/// The dose of [ingestion] as every screen of the journal shows it: unknown,
/// a count of a custom unit, or an amount, with the estimate and its
/// deviation.
String doseText(
  AppLocalizations l10n,
  Ingestion ingestion,
  String? customUnitName,
) {
  final dose = ingestion.dose;
  if (dose == null) return l10n.experienceUnknownDose;
  final text = amountText(
    l10n,
    dose,
    units: ingestion.units,
    customUnitId: ingestion.customUnitId,
    customUnitName: customUnitName,
  );
  if (!ingestion.isEstimate) return text;
  final deviation = ingestion.estimateDeviation;
  return deviation == null
      ? l10n.experienceEstimate(text)
      : l10n.experienceEstimateDeviation(text, formatDose(l10n, deviation));
}

/// The menu of one item: edit (when [onEdit] is given) and delete.
class ItemMenu extends StatelessWidget {
  /// Creates the menu for the item named [name].
  const new({
    required this.name,
    required this.onDelete,
    this.onEdit,
    super.key,
  });

  /// The item's name, for the tooltip.
  final String name;

  /// Edits the item; null when it cannot be edited.
  final VoidCallback? onEdit;

  /// Deletes the item.
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return PopupMenuButton<VoidCallback>(
      tooltip: l10n.experienceItemActions(name),
      onSelected: (action) => action(),
      itemBuilder: (_) => [
        if (onEdit != null)
          PopupMenuItem(value: onEdit, child: Text(l10n.experienceEdit)),
        PopupMenuItem(value: onDelete, child: Text(l10n.experienceDelete)),
      ],
    );
  }
}

/// One ingestion: time with its zone, substance, dose, route, consumer and
/// planned state.
class IngestionTile extends StatelessWidget {
  /// Creates the tile.
  const new({
    required this.ingestion,
    required this.name,
    required this.customUnitName,
    required this.zone,
    required this.zoneKnown,
    required this.editable,
    required this.onEdit,
    required this.onDelete,
    this.onMarkTaken,
    this.companions = const [],
    super.key,
  });

  /// The ingestion.
  final Ingestion ingestion;

  /// The journal's companions list, whose spelling the consumer is shown
  /// with (docs/adr/0038-consumer-names.md).
  final List<String> companions;

  /// The substance's name.
  final String name;

  /// The name of its custom unit, if any.
  final String? customUnitName;

  /// The experience's zone, used when the ingestion's own is unknown.
  final tz.Location zone;

  /// Whether the ingestion's stored zone was read.
  final bool zoneKnown;

  /// Whether it can be edited without changing what was stored.
  final bool editable;

  /// Edits it.
  final VoidCallback onEdit;

  /// Deletes it.
  final VoidCallback onDelete;

  /// Turns a planned ingestion into a real one (UC-04); offered only when
  /// it is planned and [editable].
  final VoidCallback? onMarkTaken;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final own =
        zoneKnown && tz.timeZoneDatabase.locations.containsKey(ingestion.zoneId)
        ? tz.getLocation(ingestion.zoneId)
        : null;
    String at(DateTime instant) => own == null
        ? l10n.experienceTimeZoneUnknown(
            formatInZone(context, instant, zone),
            zoneLabelAt(zone, instant),
          )
        : l10n.experienceTimeInZone(
            formatInZone(context, instant, own),
            own.name,
          );
    final time = ingestion.endAt == null
        ? at(ingestion.startAt)
        : l10n.experienceTimeRange(at(ingestion.startAt), at(ingestion.endAt!));
    // A blank stored name is the user; a companion is shown with the
    // journal's spelling (docs/adr/0038-consumer-names.md).
    final consumer = journalSpelling(companions, ingestion.consumerName);
    final figures = FigureStyles.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name, style: theme.textTheme.titleSmall),
                Text(time, style: figures.time),
                Text(
                  l10n.experienceDoseRoute(
                    doseText(l10n, ingestion, customUnitName),
                    routeLabel(l10n, ingestion.route),
                  ),
                  style: figures.dose,
                ),
                Text(
                  consumer == null
                      ? l10n.experienceConsumerMe
                      : l10n.experienceConsumer(consumer),
                ),
                if (stomachLabel(l10n, ingestion.stomach) case final fullness?)
                  Text(l10n.experienceStomach(fullness)),
                if (ingestion.notes.trim().isNotEmpty)
                  Text(l10n.experienceIngestionNotes(ingestion.notes)),
                if (ingestion.isPlanned)
                  Row(
                    children: [
                      const Icon(Icons.schedule, size: 18),
                      const SizedBox(width: 4),
                      Flexible(child: Text(l10n.experiencePlanned)),
                    ],
                  ),
                if (ingestion.isPlanned && editable && onMarkTaken != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.check_circle_outline),
                      label: Text(
                        l10n.redoseMarkTaken,
                        semanticsLabel: l10n.redoseMarkTakenHint(name),
                      ),
                      onPressed: onMarkTaken,
                    ),
                  ),
                if (!editable)
                  Text(
                    l10n.experienceEditUnreadable,
                    style: theme.textTheme.bodySmall!.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
          ItemMenu(
            name: name,
            onEdit: editable ? onEdit : null,
            onDelete: onDelete,
          ),
        ],
      ),
    );
  }
}

/// One rating or timed note: what it says, its time, and its menu.
class ItemTile extends StatelessWidget {
  /// Creates the tile.
  const new({
    required this.title,
    required this.time,
    required this.zone,
    required this.onEdit,
    required this.onDelete,
    this.isNote = false,
    this.detail,
    super.key,
  });

  /// What it says.
  final String title;

  /// When it applies.
  final DateTime time;

  /// The zone of its time.
  final tz.Location zone;

  /// Whether it is a timed note, marked like the timeline marks notes: in
  /// `onSurfaceVariant`, never in a stored color (ADR 0031, 0034).
  final bool isNote;

  /// A line below, such as "not shown on the timeline".
  final String? detail;

  /// Edits it.
  final VoidCallback onEdit;

  /// Deletes it.
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (isNote)
            Padding(
              padding: const EdgeInsetsDirectional.only(top: 2, end: 8),
              child: Icon(
                Icons.sticky_note_2_outlined,
                size: 20,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title),
                Text(
                  l10n.experienceTimeInZone(
                    formatInZone(context, time, zone),
                    zoneLabelAt(zone, time),
                  ),
                  style: FigureStyles.of(context).time,
                ),
                if (detail case final text?) Text(text),
              ],
            ),
          ),
          ItemMenu(name: title, onEdit: onEdit, onDelete: onDelete),
        ],
      ),
    );
  }
}

/// The dose totals of the experience (docs/adr/0018-experience-grouping.md,
/// Dose totals): per consumer, substance and unit, never mixing units, with
/// unknown doses counted next to each total and estimates flagged.
class DoseTotalsView extends StatelessWidget {
  /// Creates the totals of [ingestions].
  const new({
    required this.ingestions,
    required this.nameOf,
    required this.unitNames,
    this.companions = const [],
    super.key,
  });

  /// The experience's ingestions; planned ones are left out.
  final List<Ingestion> ingestions;

  /// The journal's companions list, whose spelling each header shows
  /// (docs/adr/0038-consumer-names.md).
  final List<String> companions;

  /// The name of a substance reference.
  final String Function(String) nameOf;

  /// The names of the custom units, by id.
  final Map<String, String> unitNames;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final totals = doseTotals(ingestions, companions: companions);
    if (totals.isEmpty) {
      return Text(ingestions.isEmpty ? '' : l10n.experienceTotalsNone);
    }
    final children = <Widget>[];
    String? consumer;
    for (final (index, total) in totals.indexed) {
      if (index == 0 || !sameConsumer(total.consumerName, consumer)) {
        consumer = total.consumerName;
        children.add(
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              consumer == null
                  ? l10n.experienceTotalsMine
                  : l10n.experienceTotalsFor(consumer),
              style: theme.textTheme.labelLarge,
            ),
          ),
        );
      }
      final amount = total.total;
      final value = amount == null
          ? l10n.experienceTotalNoKnownDose
          : amountText(
              l10n,
              amount,
              units: total.units,
              customUnitId: total.customUnitId,
              customUnitName: unitNames[total.customUnitId],
            );
      children.add(
        Text(
          l10n.experienceTotalLine(nameOf(total.substanceRef), value),
          style: FigureStyles.of(context).dose,
        ),
      );
      if (total.unknownDoses > 0) {
        children.add(Text(l10n.experienceTotalUnknown(total.unknownDoses)));
      }
      if (total.includesEstimate) {
        children.add(
          Row(
            children: [
              const Icon(Icons.info_outline, size: 18),
              const SizedBox(width: 4),
              Flexible(child: Text(l10n.experienceTotalEstimate)),
            ],
          ),
        );
      }
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: children,
    );
  }
}
