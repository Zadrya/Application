// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:material_ui/material_ui.dart';
import 'package:zadrya/features/dataset/domain/models/substance_dataset.dart';
import 'package:zadrya/features/journal/domain/models/ingestion_route.dart';
import 'package:zadrya/features/substances/domain/dose/dose_classification.dart';
import 'package:zadrya/features/substances/domain/dose/mass_unit.dart';
import 'package:zadrya/features/substances/domain/interactions/interaction_index.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

/// The localized name of [route]; a custom route keeps the name the user
/// typed.
String routeLabel(AppLocalizations l10n, IngestionRoute route) =>
    switch (route) {
      DatasetRoute(:final route) => switch (route) {
        AdministrationRoute.oral => l10n.logRouteOral,
        AdministrationRoute.sublingual => l10n.logRouteSublingual,
        AdministrationRoute.buccal => l10n.logRouteBuccal,
        AdministrationRoute.insufflated => l10n.logRouteInsufflated,
        AdministrationRoute.rectal => l10n.logRouteRectal,
        AdministrationRoute.transdermal => l10n.logRouteTransdermal,
        AdministrationRoute.subcutaneous => l10n.logRouteSubcutaneous,
        AdministrationRoute.intramuscular => l10n.logRouteIntramuscular,
        AdministrationRoute.intravenous => l10n.logRouteIntravenous,
        AdministrationRoute.smoked => l10n.logRouteSmoked,
        AdministrationRoute.inhaled => l10n.logRouteInhaled,
      },
      CustomRoute(:final name) => name,
    };

/// The localized name of a dose class.
String doseClassLabel(AppLocalizations l10n, DoseClass doseClass) =>
    switch (doseClass) {
      DoseClass.belowThreshold => l10n.logClassBelowThreshold,
      DoseClass.threshold => l10n.logClassThreshold,
      DoseClass.light => l10n.logClassLight,
      DoseClass.common => l10n.logClassCommon,
      DoseClass.strong => l10n.logClassStrong,
      DoseClass.heavy => l10n.logClassHeavy,
    };

/// The localized name of an interaction level. No level reads as "safe".
String interactionLevelLabel(AppLocalizations l10n, InteractionLevel level) =>
    switch (level) {
      InteractionLevel.dangerous => l10n.logLevelDangerous,
      InteractionLevel.unsafe => l10n.logLevelUnsafe,
      InteractionLevel.uncertain => l10n.logLevelUncertain,
      InteractionLevel.noData => l10n.logLevelNoData,
      InteractionLevel.noneKnown => l10n.logLevelNoneKnown,
    };

/// The icon of an interaction level, so that the level never depends on
/// color alone. "No known interaction" gets an information icon, never a
/// check mark.
IconData interactionLevelIcon(InteractionLevel level) => switch (level) {
  InteractionLevel.dangerous => Icons.dangerous_outlined,
  InteractionLevel.unsafe => Icons.warning_amber_outlined,
  InteractionLevel.uncertain => Icons.help_outline,
  InteractionLevel.noData => Icons.help_center_outlined,
  InteractionLevel.noneKnown => Icons.info_outline,
};

/// [value] as the form shows it: at most 15 significant digits, no
/// trailing zeros, with the locale's decimal separator.
String formatDose(AppLocalizations l10n, num value) {
  var text = roundDose(value.toDouble()).toString();
  if (text.endsWith('.0')) text = text.substring(0, text.length - 2);
  return text.replaceAll('.', l10n.logDecimalSeparator);
}
