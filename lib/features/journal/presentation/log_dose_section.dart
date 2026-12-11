// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/theme/figure_styles.dart';
import 'package:zadrya/features/dataset/domain/models/substance_dataset.dart';
import 'package:zadrya/features/journal/presentation/log_labels.dart';
import 'package:zadrya/features/substances/domain/dose/dose_classification.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

/// The dataset's dose ranges for the chosen route, each boundary or "no
/// data" (docs/SPEC.md, Logging an ingestion: dose ranges visible while
/// typing the dose).
class DoseRangesView extends StatelessWidget {
  /// Creates the view of [ranges], null when the route has none.
  const new({required this.ranges, super.key});

  /// The route's doses.
  final Dose? ranges;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final figures = FigureStyles.of(context);
    final dose = ranges;
    if (dose == null ||
        [
          dose.thresholdMin,
          dose.lightMin,
          dose.commonMin,
          dose.strongMin,
          dose.heavyMin,
        ].every((boundary) => boundary == null)) {
      return Text(l10n.logRangesNone, style: theme.textTheme.bodyMedium);
    }
    final rows = [
      (DoseClass.threshold, dose.thresholdMin),
      (DoseClass.light, dose.lightMin),
      (DoseClass.common, dose.commonMin),
      (DoseClass.strong, dose.strongMin),
      (DoseClass.heavy, dose.heavyMin),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text(l10n.logRangesTitle, style: theme.textTheme.titleSmall),
        ),
        for (final (doseClass, boundary) in rows)
          MergeSemantics(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Wrap(
                spacing: 8,
                children: [
                  Text(doseClassLabel(l10n, doseClass)),
                  Text(
                    boundary == null
                        ? l10n.logRangeNoData
                        : l10n.logRangeFrom(
                            formatDose(l10n, boundary),
                            dose.units,
                          ),
                    style: figures.time,
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// The class of the dose being typed, or why it has none. A range of
/// classes is worded as one ("light to common"); nothing reads as safe.
class DoseClassView extends StatelessWidget {
  /// Creates the view of [classification]; [units] and [datasetUnits] name
  /// the units that do not convert.
  const new({
    required this.classification,
    required this.units,
    required this.datasetUnits,
    super.key,
  });

  /// The result of `classifyDose`.
  final DoseClassification classification;

  /// The unit the dose is in.
  final String units;

  /// The dataset's unit for the route, if any.
  final String? datasetUnits;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final (icon, text) = switch (classification) {
      ClassifiedDose(:final lowest, :final highest) when lowest == highest => (
        Icons.speed,
        l10n.logDoseClass(doseClassLabel(l10n, lowest)),
      ),
      ClassifiedDose(:final lowest, :final highest) => (
        Icons.speed,
        l10n.logDoseClassRange(
          doseClassLabel(l10n, lowest),
          doseClassLabel(l10n, highest),
        ),
      ),
      UnclassifiedDose(:final reason) => (
        Icons.help_outline,
        switch (reason) {
          UnclassifiedReason.unknownDose => l10n.logUnknownDoseClass,
          UnclassifiedReason.noDoseRanges => l10n.logNoDoseRanges,
          UnclassifiedReason.invalidDoseRanges => l10n.logInvalidRanges,
          UnclassifiedReason.incompatibleUnits => l10n.logIncompatibleUnits(
            units,
            datasetUnits ?? '',
          ),
        },
      ),
    };
    return Semantics(
      liveRegion: true,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(width: 8),
          Expanded(child: Text(text, style: theme.textTheme.titleSmall)),
        ],
      ),
    );
  }
}
