// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/widgets/holds_tab.dart';
import 'package:zadrya/core/widgets/leave_own_route.dart';
import 'package:zadrya/features/journal/application/journal_providers.dart';
import 'package:zadrya/features/journal/domain/models/custom_substance.dart';
import 'package:zadrya/features/settings/domain/custom_unit_input.dart';
import 'package:zadrya/features/settings/presentation/custom_units_screen.dart';
import 'package:zadrya/features/settings/presentation/settings_widgets.dart';
import 'package:zadrya/features/substances/application/substance_catalog.dart';
import 'package:zadrya/features/substances/domain/catalog/catalog_search.dart';
import 'package:zadrya/features/substances/domain/dose/dose_text.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

/// A substance a unit can belong to.
@immutable
final class SubstanceChoice {
  /// Creates the choice.
  const new({required this.ref, required this.name, required this.baseUnit});

  /// The `substance_ref`: a canonical dataset name or a custom substance id.
  final String ref;

  /// The name shown.
  final String name;

  /// The unit a dose of it is counted in, or why there is none.
  final BaseUnit baseUnit;

  /// The base unit, when there is one.
  String? get units => switch (baseUnit) {
    SingleBaseUnit(:final units) => units,
    _ => null,
  };
}

/// The form for a new custom unit: its substance, name, unit, the dose of
/// one unit (empty when unknown) and the estimate flag
/// (docs/adr/0029-settings-screen.md, "Custom units").
class NewCustomUnitScreen extends ConsumerStatefulWidget {
  /// Creates the screen.
  const new({super.key});

  @override
  ConsumerState<NewCustomUnitScreen> createState() => _NewCustomUnitState();
}

class _NewCustomUnitState extends ConsumerState<NewCustomUnitScreen>
    with LeaveOwnRoute<NewCustomUnitScreen>, HoldsTab<NewCustomUnitScreen> {
  final _name = TextEditingController();
  final _unit = TextEditingController();
  final _dose = TextEditingController();
  SubstanceChoice? _substance;
  bool _estimate = false;
  bool _submitted = false;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _unit.dispose();
    _dose.dispose();
    super.dispose();
  }

  String get _separator => decimalSeparatorOf(context);

  DoseText get _doseInput => parseDoseText(_dose.text);

  String? _labelError(TextEditingController controller) =>
      _submitted && cleanUnitLabel(controller.text) == null
      ? AppLocalizations.of(context).settingsUnitRequired
      : null;

  String? get _doseError {
    final l10n = AppLocalizations.of(context);
    return switch (_doseInput) {
      DoseTextInvalid(error: DoseTextError.notANumber) =>
        l10n.settingsUnitDoseNotANumber('2${_separator}5'),
      DoseTextInvalid(error: DoseTextError.ambiguous) =>
        l10n.settingsUnitDoseAmbiguous('1${_separator}5', '1500'),
      DoseTextInvalid(error: DoseTextError.zero) => l10n.settingsUnitDoseZero,
      DoseTextInvalid(error: DoseTextError.tooPrecise) =>
        l10n.settingsUnitDoseTooPrecise,
      DoseTextInvalid(error: DoseTextError.outOfRange) =>
        l10n.settingsUnitDoseOutOfRange(
          formatDose(context, minTypedDose),
          formatDose(context, maxTypedDose),
        ),
      _ => null,
    };
  }

  Future<void> _pickSubstance() async {
    final chosen = await Navigator.of(context).push(
      MaterialPageRoute<SubstanceChoice>(
        fullscreenDialog: true,
        builder: (_) => const SubstancePickerScreen(),
      ),
    );
    if (chosen != null && mounted) setState(() => _substance = chosen);
  }

  Future<void> _save() async {
    setState(() => _submitted = true);
    final substance = _substance;
    final name = cleanUnitLabel(_name.text);
    final unit = cleanUnitLabel(_unit.text);
    final dose = _doseInput;
    if (substance == null ||
        substance.units == null ||
        name == null ||
        unit == null ||
        dose is DoseTextInvalid) {
      return;
    }
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _saving = true);
    try {
      await ref
          .read(customSubstanceRepositoryProvider)
          .createUnit(
            substanceRef: substance.ref,
            name: name,
            unit: unit,
            dosePerUnit: dose is DoseTextValue ? dose.value : null,
            isEstimate: _estimate,
          );
      // Still saving on screen, so that a form that closes later never saves
      // twice.
      leaveOwnRoute();
    } on RecordNotFound {
      _saveFailed();
      messenger.showSnackBar(
        SnackBar(content: Text(l10n.settingsUnitSubstanceGone)),
      );
    } on Object {
      _saveFailed();
      messenger.showSnackBar(
        SnackBar(content: Text(l10n.settingsUnitSaveFailed)),
      );
    }
  }

  void _saveFailed() {
    if (mounted) setState(() => _saving = false);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final substance = _substance;
    return Scaffold(
      appBar: AppBar(
        title: Semantics(header: true, child: Text(l10n.settingsNewUnitTitle)),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.symmetric(vertical: 16),
          children: [
            ListTile(
              title: Text(l10n.settingsUnitSubstanceLabel),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(substance?.name ?? l10n.settingsUnitChooseSubstance),
                  if (_submitted && substance == null)
                    SettingsStatusLine(
                      text: l10n.settingsUnitSubstanceRequired,
                    ),
                  if (substance != null)
                    switch (substance.baseUnit) {
                      SingleBaseUnit(:final units) => Text(
                        l10n.settingsUnitBaseUnit(units),
                      ),
                      MixedBaseUnits() => SettingsStatusLine(
                        text: l10n.settingsUnitMixedUnits,
                      ),
                      NoBaseUnit() => SettingsStatusLine(
                        text: l10n.settingsUnitNoDoseUnits,
                      ),
                    },
                ],
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: _pickSubstance,
            ),
            _Field(
              child: TextField(
                controller: _name,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  labelText: l10n.settingsUnitNameLabel,
                  helperText: l10n.settingsUnitNameHelper,
                  errorText: _labelError(_name),
                ),
                onChanged: (_) => setState(() {}),
              ),
            ),
            _Field(
              child: TextField(
                controller: _unit,
                decoration: InputDecoration(
                  labelText: l10n.settingsUnitUnitLabel,
                  helperText: l10n.settingsUnitUnitHelper,
                  errorText: _labelError(_unit),
                ),
                onChanged: (_) => setState(() {}),
              ),
            ),
            _Field(
              child: TextField(
                controller: _dose,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText: l10n.settingsUnitDoseLabel,
                  helperText: switch (substance?.units) {
                    final units? => l10n.settingsUnitDoseHelper(units),
                    null => l10n.settingsUnitDoseHelperNoUnits,
                  },
                  helperMaxLines: 3,
                  errorText: _doseError,
                  errorMaxLines: 3,
                ),
                onChanged: (_) => setState(() {}),
              ),
            ),
            SwitchListTile(
              title: Text(l10n.settingsUnitEstimateLabel),
              value: _estimate,
              onChanged: (value) => setState(() => _estimate = value),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: FilledButton(
                onPressed: _saving ? null : _save,
                child: Text(l10n.settingsUnitSave),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Field extends StatelessWidget {
  const new({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) =>
      Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 8), child: child);
}

/// Chooses the substance of a new unit: the user's custom substances that
/// match the search, then the dataset's (ADR 0025's search). Returns a
/// [SubstanceChoice] when one is tapped.
class SubstancePickerScreen extends ConsumerStatefulWidget {
  /// Creates the screen.
  const new({super.key});

  @override
  ConsumerState<SubstancePickerScreen> createState() => _PickerState();
}

class _PickerState extends ConsumerState<SubstancePickerScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final catalog = ref.watch(substanceCatalogProvider);
    final custom = [
      for (final s in searchByName(
        _query,
        ref.watch(customSubstancesProvider).value?.items ??
            const <CustomSubstance>[],
        nameOf: (s) => s.name,
      ))
        SubstanceChoice(
          ref: s.id,
          name: s.name,
          baseUnit: SingleBaseUnit(s.units),
        ),
    ];
    final dataset = switch (catalog.value) {
      final catalog? => [
        for (final match in catalog.search.search(_query))
          SubstanceChoice(
            ref: match.substance.name,
            name: match.substance.name,
            baseUnit: baseUnitOf(match.substance),
          ),
      ],
      null => const <SubstanceChoice>[],
    };
    final choices = [...custom, ...dataset];
    return Scaffold(
      appBar: AppBar(
        title: Semantics(
          header: true,
          child: Text(l10n.settingsUnitChooseSubstance),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: TextField(
                decoration: InputDecoration(
                  labelText: l10n.settingsUnitSearchLabel,
                  prefixIcon: const Icon(Icons.search),
                ),
                onChanged: (value) => setState(() => _query = value),
              ),
            ),
            if (catalog.hasError)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: SettingsStatusLine(text: l10n.settingsUnitCatalogFailed),
              )
            else if (!catalog.hasValue)
              const LinearProgressIndicator(),
            Expanded(
              child: choices.isEmpty && catalog.hasValue
                  ? Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text(l10n.settingsUnitNoMatch),
                    )
                  : ListView.builder(
                      itemCount: choices.length,
                      itemBuilder: (context, index) {
                        final choice = choices[index];
                        return ListTile(
                          title: Text(choice.name),
                          subtitle: index < custom.length
                              ? Text(l10n.settingsUnitCustomSubstance)
                              : null,
                          onTap: () => Navigator.of(context).pop(choice),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
