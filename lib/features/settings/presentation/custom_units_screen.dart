// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/theme/figure_styles.dart';
import 'package:zadrya/features/dataset/domain/models/substance_dataset.dart';
import 'package:zadrya/features/journal/application/journal_providers.dart';
import 'package:zadrya/features/journal/domain/models/custom_substance.dart';
import 'package:zadrya/features/journal/domain/models/custom_unit.dart';
import 'package:zadrya/features/settings/presentation/settings_widgets.dart';
import 'package:zadrya/features/substances/application/substance_catalog.dart';
import 'package:zadrya/features/substances/domain/dose/dose_text.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

/// The custom units of every substance: active ones by substance, then the
/// archived ones. Units are added and archived or restored here, and deleted
/// while no ingestion counts in them, never edited, so a past dose never
/// changes meaning
/// (docs/adr/0029-settings-screen.md, "Custom units").
class CustomUnitsScreen extends ConsumerWidget {
  /// Creates the screen.
  const new({super.key});

  /// The location of the form for a new unit.
  static const newUnitLocation = '/settings/custom-units/new';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final units = ref.watch(customUnitsProvider);
    return Scaffold(
      appBar: AppBar(
        title: Semantics(
          header: true,
          child: Text(l10n.settingsCustomUnitsTitle),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.go(newUnitLocation),
        icon: const Icon(Icons.add),
        label: Text(l10n.settingsUnitAdd),
      ),
      body: SafeArea(
        child: units.hasError
            ? ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  SettingsStatusLine(text: l10n.settingsUnitsLoadFailed),
                ],
              )
            : switch (units.value) {
                final read? => _UnitList(read: read),
                null => const Center(child: CircularProgressIndicator()),
              },
      ),
    );
  }
}

class _UnitList extends ConsumerWidget {
  const new({required this.read});

  final JournalRead<CustomUnit> read;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final names = SubstanceNames(
      custom: ref.watch(customSubstancesProvider).value?.items ?? const [],
      catalog: ref.watch(substanceCatalogProvider).value,
      l10n: l10n,
    );
    final usedRead = ref.watch(usedCustomUnitsProvider);
    final used = usedRead.hasError ? null : usedRead.value;
    final active = <String, List<CustomUnit>>{};
    final archived = <CustomUnit>[];
    for (final unit in read.items) {
      if (unit.archived) {
        archived.add(unit);
      } else {
        (active[unit.substanceRef] ??= []).add(unit);
      }
    }
    final substances = active.keys.toList()
      ..sort((a, b) => names.name(a).compareTo(names.name(b)));
    return ListView(
      // Room for the floating button over the last row.
      padding: const EdgeInsets.only(top: 8, bottom: 96),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text(l10n.settingsUnitsEditNote),
        ),
        if (read.problems.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: SettingsStatusLine(
              text: l10n.settingsUnitsSkipped(read.problems.length),
            ),
          ),
        if (usedRead.hasError)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: SettingsStatusLine(text: l10n.settingsUnitsUseUnreadable),
          ),
        if (read.items.isEmpty)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(l10n.settingsUnitsEmpty),
          ),
        for (final substance in substances) ...[
          SettingsSectionHeading(names.name(substance)),
          for (final unit in active[substance]!)
            _UnitTile(
              unit: unit,
              names: names,
              isUsed: used?.contains(unit.id),
            ),
        ],
        if (archived.isNotEmpty) ...[
          SettingsSectionHeading(l10n.settingsUnitsArchivedHeading),
          for (final unit in archived)
            _UnitTile(
              unit: unit,
              names: names,
              isUsed: used?.contains(unit.id),
            ),
        ],
      ],
    );
  }
}

/// The names and units of substances, by reference: a custom substance id
/// or a canonical dataset name.
final class SubstanceNames {
  /// Creates the lookup.
  new({
    required List<CustomSubstance> custom,
    required this.catalog,
    required this.l10n,
  }) : _custom = {for (final s in custom) s.id: s};

  /// The dataset, when it is loaded.
  final SubstanceCatalog? catalog;

  /// The messages.
  final AppLocalizations l10n;

  final Map<String, CustomSubstance> _custom;

  static final _uuid = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-7[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
  );

  /// The name to show for [ref].
  String name(String ref) {
    if (_custom[ref] case final substance?) return substance.name;
    if (isMissingCustom(ref)) return l10n.settingsUnknownSubstance;
    return ref;
  }

  /// The units a dose of [ref] is counted in, when there is only one: a
  /// custom substance's units, or the one unit of every dose range of a
  /// dataset substance; null otherwise.
  String? units(String ref) {
    if (_custom[ref] case final substance?) return substance.units;
    return switch (catalog?.substance(ref)) {
      final substance? => switch (baseUnitOf(substance)) {
        SingleBaseUnit(:final units) => units,
        _ => null,
      },
      null => null,
    };
  }

  /// Whether [ref] names a custom substance that is not stored.
  bool isMissingCustom(String ref) =>
      !_custom.containsKey(ref) && _uuid.hasMatch(ref);
}

/// The base unit of a dataset substance: the one unit every dose range of
/// it uses (docs/adr/0029-settings-screen.md, "Base unit").
sealed class BaseUnit {
  const new();
}

/// Every dose range uses [units].
final class SingleBaseUnit extends BaseUnit {
  /// Creates the result.
  const new(this.units);

  /// The base unit.
  final String units;
}

/// The routes use different units: a dose per unit would mean different
/// amounts on different routes.
final class MixedBaseUnits extends BaseUnit {
  /// Creates the result.
  const new();
}

/// No dose range at all: nothing to count a unit in.
final class NoBaseUnit extends BaseUnit {
  /// Creates the result.
  const new();
}

/// The base unit of [substance].
BaseUnit baseUnitOf(Substance substance) {
  final units = {
    for (final roa in substance.roas)
      if (roa.dose case final dose?) dose.units,
  };
  return switch (units.length) {
    0 => const NoBaseUnit(),
    1 => SingleBaseUnit(units.single),
    _ => const MixedBaseUnits(),
  };
}

/// The decimal separator of the reading language: `,` or `.`.
String decimalSeparatorOf(BuildContext context) =>
    NumberFormat.decimalPattern(Localizations.localeOf(context).toLanguageTag())
            .symbols
            .DECIMAL_SEP ==
        ','
    ? ','
    : '.';

/// [value] as every dose is shown, in the reading language
/// ([formatDoseText]).
String formatDose(BuildContext context, double value) =>
    formatDoseText(value, decimalSeparator: decimalSeparatorOf(context));

class _UnitTile extends ConsumerWidget {
  const new({required this.unit, required this.names, required this.isUsed});

  final CustomUnit unit;
  final SubstanceNames names;

  /// Whether an ingestion counts in it, null while that is not known.
  final bool? isUsed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final units = names.units(unit.substanceRef);
    final missing = names.isMissingCustom(unit.substanceRef);
    final dose = switch (unit.dosePerUnit) {
      null => l10n.settingsUnitDoseUnknown(unit.unit),
      final value when units != null => l10n.settingsUnitDose(
        unit.unit,
        formatDose(context, value),
        units,
      ),
      final value => l10n.settingsUnitDoseNoUnits(
        unit.unit,
        formatDose(context, value),
      ),
    };
    return ListTile(
      title: Text(unit.name),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(dose, style: FigureStyles.of(context).time),
          if (unit.isEstimate && unit.dosePerUnit != null)
            Text(l10n.settingsUnitEstimated),
          if (unit.archived) ...[
            Text(names.name(unit.substanceRef)),
            Text(l10n.settingsUnitArchivedState),
          ],
          if (missing) Text(l10n.settingsUnitMissingSubstance),
          if (isUsed ?? false) Text(l10n.settingsUnitInUse),
        ],
      ),
      trailing: missing && isUsed != false
          ? null
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!missing)
                  IconButton(
                    tooltip: unit.archived
                        ? l10n.settingsUnitRestore(unit.name)
                        : l10n.settingsUnitArchive(unit.name),
                    icon: Icon(
                      unit.archived
                          ? Icons.unarchive_outlined
                          : Icons.archive_outlined,
                    ),
                    onPressed: () => _toggle(context, ref),
                  ),
                if (isUsed == false)
                  IconButton(
                    tooltip: l10n.settingsUnitDelete(unit.name),
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () => _delete(context, ref),
                  ),
              ],
            ),
    );
  }

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final repository = ref.read(customSubstanceRepositoryProvider);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Semantics(
          header: true,
          child: Text(l10n.settingsUnitDeleteQuestion(unit.name)),
        ),
        content: Text(l10n.settingsUnitDeleteBody),
        scrollable: true,
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.settingsUnitDeleteConfirm),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    String outcome;
    try {
      await repository.deleteUnit(unit.id);
      outcome = l10n.settingsUnitDeletedDone(unit.name);
    } on RecordNotFound {
      // Already gone, which is what the user asked for.
      outcome = l10n.settingsUnitDeletedDone(unit.name);
    } on CustomUnitInUse {
      outcome = l10n.settingsUnitInUse;
    } on Object {
      outcome = l10n.settingsUnitDeleteFailed;
    }
    messenger.showSnackBar(SnackBar(content: Text(outcome)));
  }

  Future<void> _toggle(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final archive = !unit.archived;
    try {
      await ref
          .read(customSubstanceRepositoryProvider)
          .updateUnit(
            CustomUnit(
              id: unit.id,
              substanceRef: unit.substanceRef,
              name: unit.name,
              unit: unit.unit,
              createdAt: unit.createdAt,
              dosePerUnit: unit.dosePerUnit,
              isEstimate: unit.isEstimate,
              archived: archive,
            ),
          );
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            archive
                ? l10n.settingsUnitArchivedDone(unit.name)
                : l10n.settingsUnitRestoredDone(unit.name),
          ),
        ),
      );
    } on Object {
      messenger.showSnackBar(
        SnackBar(content: Text(l10n.settingsUnitChangeFailed)),
      );
    }
  }
}
