// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/domain/substance_colors.dart';
import 'package:zadrya/core/theme/figure_styles.dart';
import 'package:zadrya/core/time/time_providers.dart';
import 'package:zadrya/core/widgets/holds_tab.dart';
import 'package:zadrya/core/widgets/leave_own_route.dart';
import 'package:zadrya/features/dataset/application/active_dataset.dart';
import 'package:zadrya/features/dataset/domain/models/substance_dataset.dart';
import 'package:zadrya/features/journal/application/journal_providers.dart';
import 'package:zadrya/features/journal/domain/consumer_names.dart';
import 'package:zadrya/features/journal/domain/experience_grouping.dart';
import 'package:zadrya/features/journal/domain/logging_inputs.dart';
import 'package:zadrya/features/journal/domain/models/custom_substance.dart';
import 'package:zadrya/features/journal/domain/models/custom_unit.dart';
import 'package:zadrya/features/journal/domain/models/experience.dart';
import 'package:zadrya/features/journal/domain/models/ingestion.dart';
import 'package:zadrya/features/journal/domain/models/ingestion_route.dart';
import 'package:zadrya/features/journal/domain/redose_plan.dart';
import 'package:zadrya/features/journal/presentation/interaction_warning_screen.dart';
import 'package:zadrya/features/journal/presentation/log_dose_section.dart';
import 'package:zadrya/features/journal/presentation/log_labels.dart';
import 'package:zadrya/features/journal/presentation/substance_color_tile.dart';
import 'package:zadrya/features/journal/presentation/substance_picker.dart';
import 'package:zadrya/features/reminders/presentation/planned_dose_switch.dart';
import 'package:zadrya/features/settings/application/settings_providers.dart';
import 'package:zadrya/features/substances/domain/dose/dose_classification.dart';
import 'package:zadrya/features/substances/domain/dose/dose_text.dart';
import 'package:zadrya/features/substances/domain/interactions/interaction_index.dart';
import 'package:zadrya/features/substances/domain/interactions/logging_check.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

/// How long the snackbar offers to undo a log (UC-03: a 5 s undo).
const undoDuration = Duration(seconds: 5);

/// The form that logs an ingestion (UC-02,
/// docs/adr/0027-logging-an-ingestion.md), or edits [editing] (UC-03,
/// docs/adr/0034-experience-screen.md): then it is filled in with the
/// ingestion, which stays in its experience and keeps its zone and planned
/// state, and it closes with the [IngestionChange] written. With
/// [redoseOf] it plans a redose (UC-04, docs/adr/0036-plan-redose.md): it
/// starts from that ingestion's substance, consumer, route and unit, at the
/// suggested time, and logs a planned ingestion into its experience.
class LogIngestionScreen extends ConsumerStatefulWidget {
  /// Creates the form. At most one of [editing] and [redoseOf] is given;
  /// [markingTaken] needs a planned [editing].
  const new({this.editing, this.redoseOf, this.markingTaken = false, super.key})
    : assert(editing == null || redoseOf == null, 'edit or plan, not both'),
      assert(
        !markingTaken || editing != null,
        'only a planned ingestion is marked as taken',
      );

  /// The ingestion to edit; null to log a new one.
  final Ingestion? editing;

  /// The ingestion a planned redose starts from; null when not planning.
  final Ingestion? redoseOf;

  /// Whether [editing], a planned time range, is being marked as taken: it
  /// is saved as taken, at times that cannot be in the future
  /// (docs/adr/0036-plan-redose.md, Mark as taken).
  final bool markingTaken;

  @override
  ConsumerState<LogIngestionScreen> createState() => _LogIngestionState();
}

/// The experience choice: automatic, a new one, or a stored one by id.
const _automatic = '';
const _forceNew = 'new';

class _LogIngestionState extends ConsumerState<LogIngestionScreen>
    with LeaveOwnRoute<LogIngestionScreen>, HoldsTab<LogIngestionScreen> {
  LogSubstance? _substance;
  IngestionRoute? _route;
  final _dose = TextEditingController();
  final _deviation = TextEditingController();
  final _consumer = TextEditingController();
  final _notes = TextEditingController();

  /// How full the stomach was, null when not given.
  String? _stomach;
  bool _unknownDose = false;
  bool _estimate = false;

  /// The plain unit: the one stored, picked, or shown when a number was
  /// typed. While it is null, the unit is the default of the substance and
  /// route. It can be set without a number: in an edit or a redose, after a
  /// unit was picked, or once a typed number is cleared.
  String? _unit;

  /// The unit a number was typed in that the substance chosen afterwards
  /// does not offer, until the user picks one.
  String? _lostUnit;

  /// Whether a number was typed while nothing said its unit. A unit that
  /// another route or substance brings is then not the number's: the user
  /// picks one.
  bool _typedWithoutUnit = false;

  /// The custom unit the dose counts, by id: the one of the ingestion edited
  /// or planned again, or the one picked. It stays set when the unit is not
  /// offered, so that a count never turns into an amount in the base unit.
  String? _customUnitId;
  late DateTime _start;
  DateTime? _end;
  bool _planned = false;

  /// The color picked for the substance, stored with the dose.
  SubstanceColor? _color;
  String _experienceChoice = _automatic;
  bool _saving = false;
  String? _error;
  bool _filledDoses = false;

  /// The dose and deviation of the ingestion edited as first written in the
  /// fields: while a field still reads so, its stored value is kept as is,
  /// never parsed again (a stored 1.125 or a deviation of 0 stays).
  String? _storedDoseText;
  String? _storedDeviationText;

  /// Whether the start time is set; a plan without a suggested time starts
  /// without one, which the user must pick.
  bool _timeChosen = true;

  /// The suggested time of a planned redose, once the journal is read.
  RedoseSuggestion? _suggestion;

  /// Whether the start time is the suggested one, not picked by the user.
  bool _startSuggested = false;

  @override
  void initState() {
    super.initState();
    _start = ref.read(clockProvider).now().toLocal();
    if (widget.editing case final editing?) {
      _start = editing.startAt.toLocal();
      _end = editing.endAt?.toLocal();
      _planned = editing.isPlanned;
      _route = editing.route;
      // An unknown dose may have been stored without a unit: once it is
      // known, the user picks one.
      _unit = editing.dose == null ? _unitOrNull(editing.units) : editing.units;
      _unknownDose = editing.dose == null;
      _estimate = editing.isEstimate;
      _customUnitId = editing.customUnitId;
      _consumer.text = editing.consumerName ?? '';
      _notes.text = editing.notes;
      _stomach = editing.stomach;
    }
    if (widget.redoseOf case final template?) {
      _planned = true;
      _timeChosen = false;
      _route = template.route;
      _unit = _unitOrNull(template.units);
      _customUnitId = template.customUnitId;
      _consumer.text = template.consumerName ?? '';
    }
    for (final controller in [_dose, _deviation]) {
      controller.addListener(() => setState(() {}));
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // The doses are written in the language's decimal separator.
    final editing = widget.editing;
    if (editing == null || _filledDoses) return;
    _filledDoses = true;
    final l10n = AppLocalizations.of(context);
    if (editing.dose case final dose?) {
      _dose.text = _storedDoseText = formatDose(l10n, dose);
    }
    if (editing.estimateDeviation case final deviation?) {
      _deviation.text = _storedDeviationText = formatDose(l10n, deviation);
    }
  }

  /// [picked] as it is stored now: one of the user's own can have been changed
  /// from its page while this form was open. One just added may not be in
  /// [custom] yet.
  LogSubstance? _current(LogSubstance? picked, List<CustomSubstance> custom) {
    final stored = custom.where((s) => s.id == picked?.custom?.id).firstOrNull;
    return stored == null ? picked : LogSubstance.custom(stored);
  }

  /// The substance of the ingestion edited, once the catalog is read.
  LogSubstance? _editedSubstance(
    SubstanceDataset? dataset,
    List<CustomSubstance> custom,
  ) {
    final ref = (widget.editing ?? widget.redoseOf)?.substanceRef;
    if (ref == null || dataset == null) return null;
    for (final substance in dataset.substances) {
      if (substance.name == ref) return LogSubstance.catalog(substance);
    }
    for (final substance in custom) {
      if (substance.id == ref) return LogSubstance.custom(substance);
    }
    return LogSubstance.unlisted(ref);
  }

  @override
  void dispose() {
    for (final controller in [_dose, _deviation, _consumer, _notes]) {
      controller.dispose();
    }
    super.dispose();
  }

  static String? _unitOrNull(String stored) =>
      stored.trim().isEmpty ? null : stored;

  /// The name of [route], marked when the catalog substance has no dose data
  /// for it. One of the user's own has none for any route: no mark then.
  String _routeText(
    AppLocalizations l10n,
    LogSubstance substance,
    IngestionRoute route,
  ) {
    final label = routeLabel(l10n, route);
    return substance.catalog == null || hasDoseData(_rangesOf(substance, route))
        ? label
        : l10n.logRouteNoDoseData(label);
  }

  /// The unit a dose of [substance] by [route] starts with, if any.
  String? _startingUnit(LogSubstance? substance, IngestionRoute? route) =>
      startingUnit(
        customSubstanceUnits: substance?.custom?.units,
        routeUnits: _rangesOf(substance, route)?.units,
        catalogDoseUnits: _doseUnitsOf(substance),
      );

  /// The dose units of the routes of [substance] that have doses.
  List<String> _doseUnitsOf(LogSubstance? substance) => [
    for (final roa in substance?.catalog?.roas ?? const <Roa>[])
      ?roa.dose?.units,
  ];

  /// Whether a dose or a deviation is typed, also while the form hides it:
  /// its unit then changes only when the user picks another one.
  bool get _hasNumber =>
      _dose.text.trim().isNotEmpty || _deviation.text.trim().isNotEmpty;

  Dose? _rangesOf(LogSubstance? substance, IngestionRoute? route) {
    if (substance?.catalog == null || route is! DatasetRoute) return null;
    for (final roa in substance!.catalog!.roas) {
      if (roa.route == route.route) return roa.dose;
    }
    return null;
  }

  Future<void> _pickSubstance(
    SubstanceDataset dataset,
    List<CustomSubstance> custom,
    List<Ingestion> ingestions,
  ) async {
    final recent = <LogSubstance>[];
    for (final ingestion in ingestions.reversed) {
      if (recent.length == 5) break;
      final ref = ingestion.substanceRef;
      if (recent.any((s) => s.ref == ref)) continue;
      final catalog = dataset.substances.where((s) => s.name == ref);
      final own = custom.where((s) => s.id == ref);
      if (catalog.isNotEmpty) recent.add(LogSubstance.catalog(catalog.first));
      if (own.isNotEmpty) recent.add(LogSubstance.custom(own.first));
    }
    final picked = await Navigator.of(context).push<LogSubstance>(
      MaterialPageRoute(
        builder: (_) => SubstancePickerScreen(
          catalog: dataset.substances,
          custom: custom,
          recent: recent,
        ),
      ),
    );
    if (picked == null || !mounted) return;
    final before = _substance ?? _editedSubstance(dataset, custom);
    // The journal as it is now. Until it is read nothing says which route the
    // user logged last, so none is chosen.
    final journal = ref.read(allIngestionsProvider);
    final logged = journal.hasError ? null : journal.value?.items;
    setState(() {
      _substance = picked;
      _color = null;
      // The same substance picked again keeps the route chosen for it.
      if (picked.ref != before?.ref) {
        _route = logged == null
            ? null
            : startingRoute(
                substanceRef: picked.ref,
                ingestions: logged,
                roas: picked.catalog?.roas ?? const <Roa>[],
              );
      }
      if (!_hasNumber) {
        _unit = _lostUnit = _customUnitId = null;
      } else if (_customUnitId != null) {
        // The number counts the custom unit, which is then not offered.
        _unit = _lostUnit = null;
      } else if (_unit ?? _lostUnit case final typedIn?) {
        _unit = unitKept(typedIn, baseUnit: _startingUnit(picked, _route));
        _lostUnit = _unit == null ? typedIn : null;
      }
    });
  }

  Future<DateTime?> _pickDateTime(DateTime initial) async {
    final date = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (date == null || !mounted) return null;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial),
    );
    if (time == null) return null;
    return DateTime(date.year, date.month, date.day, time.hour, time.minute);
  }

  String _experienceLabel(
    MaterialLocalizations material,
    AppLocalizations l10n,
    Experience experience,
  ) {
    if (experience.title.trim().isNotEmpty) return experience.title;
    final at = experience.sortAt.toLocal();
    return l10n.logExperienceUntitled(
      material.formatMediumDate(at),
      material.formatTimeOfDay(TimeOfDay.fromDateTime(at)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final material = MaterialLocalizations.of(context);
    final theme = Theme.of(context);
    final datasetRead = ref.watch(activeDatasetProvider);
    // A value read before an error is stale: none is used.
    final dataset = datasetRead.hasError ? null : datasetRead.value;
    final customRead = ref.watch(customSubstancesProvider);
    // The interaction check resolves a custom substance by its name: one
    // named like a catalog substance is checked as that substance. Without
    // the custom substances nothing is saved (ADR 0019, fail closed).
    final customList = customRead.hasError ? null : customRead.value?.items;
    final custom = customList ?? const <CustomSubstance>[];
    final unitsRead = ref.watch(customUnitsProvider);
    final units =
        (unitsRead.hasError ? null : unitsRead.value?.items) ??
        const <CustomUnit>[];
    // The interaction check reads the whole journal and the companions'
    // names: until both are read, or when either fails, nothing is saved.
    final ingestionsRead = ref.watch(allIngestionsProvider);
    final companionsRead = ref.watch(companionNamesProvider);
    final journalFailed = ingestionsRead.hasError || companionsRead.hasError;
    final journalRead = !journalFailed ? ingestionsRead.value : null;
    final companions = !journalFailed ? companionsRead.value : null;
    final ingestions = journalRead?.items ?? const <Ingestion>[];
    final skippedRows = journalRead == null
        ? 0
        : journalRead.problems.whereType<SkippedRow>().length;
    final experiences =
        ref.watch(experiencesProvider).value?.items ?? const <Experience>[];
    // The preview never guesses the window: hidden until it is read, and
    // said so when it cannot be.
    final windowRead = ref.watch(groupingWindowSettingProvider);
    final windowSetting = windowRead.hasError ? null : windowRead.value;
    final zoneRead = ref.watch(currentDeviceZoneProvider);
    // A zone read before an error is stale: none is used.
    final zone = zoneRead.hasError ? null : zoneRead.value;
    final now = ref.watch(clockProvider).now();
    final editing = widget.editing;
    final redoseOf = widget.redoseOf;
    // The suggested time is computed once, when the catalog and the journal
    // are read, from the time the form opened.
    // Rows that could not be read may hide an earlier dose: no suggestion
    // then (docs/adr/0036-plan-redose.md, Suggested time).
    final suggestionBlocked = redoseOf != null && skippedRows > 0;
    // Rows that could not be read may also appear after the time was
    // suggested: that time may then be too early, so it is cleared and the
    // user chooses one, as when the rows were there from the start.
    if (suggestionBlocked && _startSuggested) {
      _startSuggested = false;
      _timeChosen = false;
      _suggestion = null;
    }
    if (redoseOf != null &&
        !suggestionBlocked &&
        _suggestion == null &&
        dataset != null &&
        journalRead != null) {
      final substance = _editedSubstance(dataset, custom);
      final suggestion = suggestRedoseTime(
        substanceRef: redoseOf.substanceRef,
        consumerName: redoseOf.consumerName,
        ingestions: ingestions,
        roas: substance?.catalog?.roas ?? const <Roa>[],
        now: now,
      );
      _suggestion = suggestion;
      if (suggestion is SuggestedRedoseTime && !_timeChosen) {
        _start = suggestion.at.toLocal();
        _timeChosen = true;
        _startSuggested = true;
      }
    }
    final suggestion = suggestionBlocked ? null : _suggestion;
    // A time picked before a suggestion of "now" is only seconds earlier
    // once the picker drops them: no notice then.
    final suggestedAt =
        suggestion is SuggestedRedoseTime && suggestion.basis != RedoseBasis.now
        ? suggestion.at
        : null;

    final substance =
        _current(_substance, custom) ?? _editedSubstance(dataset, custom);
    final route = _route;
    // An edited ingestion keeps its route and unit even when the catalog
    // no longer offers them: nothing changes unless the user changes it.
    final routes = <IngestionRoute>{
      for (final option in routeChoices(
        substance?.catalog?.roas ?? const <Roa>[],
      ))
        DatasetRoute(option),
      // Also once another one is chosen, so that it can be chosen again.
      ?widget.editing?.route,
      ?widget.redoseOf?.route,
      ?route,
    };
    final ranges = _rangesOf(substance, route);
    final baseUnit = customUnitBaseUnit(
      customSubstanceUnits: substance?.custom?.units,
      catalogDoseUnits: _doseUnitsOf(substance),
    );
    // Plain units follow the chosen route; custom units count in the
    // substance-wide base unit.
    final defaultUnit = _startingUnit(substance, route);
    final offered = unitChoices(defaultUnit);
    final choices = [
      ...offered,
      if (_unit != null && !offered.contains(_unit)) _unit!,
    ];
    if (!_hasNumber) _typedWithoutUnit = false;
    // Null when nothing says the unit: never the first one of the list.
    final unit = _unit ?? (_typedWithoutUnit ? null : defaultUnit);
    // From now on the number is in the unit shown next to it, whatever the
    // default becomes.
    if (_hasNumber &&
        substance != null &&
        route != null &&
        _customUnitId == null &&
        _lostUnit == null) {
      _unit = unit;
      _typedWithoutUnit = unit == null;
    }
    // The dose per unit is in the base unit of when the dose was stored: 100
    // mg are not 100 g because the dataset changed its unit.
    final counted = editing ?? redoseOf;
    final staleUnitId = counted != null && counted.units != baseUnit
        ? counted.customUnitId
        : null;
    final offeredUnits = [
      if (substance != null && baseUnit != null)
        for (final u in units)
          if (u.substanceRef == substance.ref &&
              u.id != staleUnitId &&
              (!u.archived || u.id == editing?.customUnitId))
            u,
    ];
    final customUnit = _unknownDose
        ? null
        : offeredUnits.where((u) => u.id == _customUnitId).firstOrNull;
    // Saving a count without its custom unit would change what the dose
    // means: the form refuses rather than guess.
    final countsCustomUnit =
        _customUnitId != null && customUnit == null && !_unknownDose;
    // Until the units are read, nothing says which one the dose counts.
    final customUnitLoading =
        countsCustomUnit && !unitsRead.hasError && unitsRead.value == null;
    final customUnitMissing = countsCustomUnit && !customUnitLoading;
    // A count of a unit that is not known is not an amount in the base unit:
    // it has no dose class, and no unit is chosen for it.
    // Neither has a number of a unit that is not offered.
    final missingUnit = customUnitMissing
        ? units.where((u) => u.id == _customUnitId).firstOrNull?.name ??
              l10n.statsCustomUnitMissing
        : _unknownDose
        ? null
        : _lostUnit;
    final noUnit =
        !_unknownDose &&
        _customUnitId == null &&
        _lostUnit == null &&
        unit == null;
    final unitUnknown = customUnitLoading || missingUnit != null || noUnit;
    final dose = _DoseState.of(
      l10n: l10n,
      doseText: _dose.text,
      deviationText: _deviation.text,
      unknown: _unknownDose,
      estimate: _estimate,
      customUnit: customUnit,
      storedDose: _dose.text == _storedDoseText ? editing?.dose : null,
      storedDeviation: _deviation.text == _storedDeviationText
          ? editing?.estimateDeviation
          : null,
    );
    // Only an unknown dose is stored without a unit, as an imported one can
    // be: an edit that does not change it keeps what it has.
    final doseUnits = customUnit != null
        ? baseUnit!
        : _unknownDose &&
              editing != null &&
              editing.dose == null &&
              editing.substanceRef == substance?.ref
        ? editing.units
        : unit ?? '';
    final classification = dose.showsClass && !unitUnknown
        ? classifyDose(
            ranges: ranges,
            amount: dose.amount,
            units: doseUnits,
            deviation: dose.deviation,
          )
        : null;

    final startUtc = _start.toUtc();
    final endUtc = _end?.toUtc();
    final future = startUtc.isAfter(now) || (endUtc?.isAfter(now) ?? false);
    final running = future && !startUtc.isAfter(now);
    // An edited ingestion keeps its planned state: a dose that was taken
    // never moves to the future, and is never turned planned silently.
    final planned =
        !widget.markingTaken &&
        (editing?.isPlanned ?? (redoseOf != null || _planned || future));
    final futureTaken = editing != null && !planned && future;
    final endBeforeStart = endUtc != null && endUtc.isBefore(startUtc);

    final override = redoseOf != null
        ? ChooseExperience(redoseOf.experienceId)
        : switch (_experienceChoice) {
            _automatic => null,
            _forceNew => const ForceNewExperience(),
            final id => ChooseExperience(id),
          };
    final assignment = endBeforeStart || windowSetting == null
        ? null
        : assignExperience(
            startAt: _whole(startUtc),
            endAt: endUtc == null ? null : _whole(endUtc),
            existing: ingestions,
            window: windowSetting.value,
            override: override,
          );
    final recentExperiences = [...experiences]
      ..sort((a, b) => b.sortAt.compareTo(a.sortAt));
    final pickable = recentExperiences.take(5).toList();
    if (_experienceChoice != _automatic &&
        _experienceChoice != _forceNew &&
        !pickable.any((e) => e.id == _experienceChoice)) {
      pickable.addAll(experiences.where((e) => e.id == _experienceChoice));
    }

    String timeText(DateTime at) =>
        '${material.formatMediumDate(at)} '
        '${material.formatTimeOfDay(TimeOfDay.fromDateTime(at))}';

    final canSave =
        dataset != null &&
        customList != null &&
        journalRead != null &&
        companions != null &&
        zone != null &&
        substance != null &&
        route != null &&
        dose.isComplete &&
        !endBeforeStart &&
        !unitUnknown &&
        !futureTaken &&
        _timeChosen &&
        !_saving;

    return Scaffold(
      appBar: AppBar(
        title: Semantics(
          header: true,
          child: Text(
            widget.markingTaken
                ? l10n.redoseMarkTaken
                : redoseOf != null
                ? l10n.redosePlanTitle
                : editing == null
                ? l10n.logIngestionTitle
                : l10n.experienceEditIngestionTitle,
          ),
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _Section(title: l10n.logSubstanceLabel),
            ListTile(
              contentPadding: EdgeInsets.zero,
              minTileHeight: 48,
              title: Text(substance?.name ?? l10n.logSubstanceChoose),
              trailing: const Icon(Icons.chevron_right),
              // A redose is of the same substance.
              enabled: dataset != null && redoseOf == null,
              onTap: dataset == null || redoseOf != null
                  ? null
                  : () => _pickSubstance(dataset, custom, ingestions),
            ),
            if (datasetRead.hasError)
              _Notice(text: l10n.logDatasetUnavailable, isError: true),
            if (substance != null)
              DropdownButtonFormField<IngestionRoute>(
                // A new substance resets the field to its own route.
                key: ValueKey(('route', substance.ref)),
                initialValue: route,
                isExpanded: true,
                hint: Text(l10n.logRouteChoose),
                // The field has one line: the mark is in the menu only, and
                // the ranges below say that there is no data.
                selectedItemBuilder: (context) => [
                  for (final option in routes)
                    Text(
                      routeLabel(l10n, option),
                      overflow: TextOverflow.ellipsis,
                    ),
                ],
                decoration: InputDecoration(
                  labelText: l10n.logRouteLabel,
                  helperText: route == null ? l10n.logRouteChooseHelper : null,
                  helperMaxLines: 6,
                ),
                items: [
                  for (final option in routes)
                    DropdownMenuItem(
                      value: option,
                      child: Text(_routeText(l10n, substance, option)),
                    ),
                ],
                onChanged: (value) => setState(() {
                  // Not the unit: 2 g by another route is still 2 g.
                  _route = value;
                  // The unit that was not offered may be this route's.
                  if (_lostUnit case final typedIn?) {
                    _unit = unitKept(
                      typedIn,
                      baseUnit: _startingUnit(substance, value),
                    );
                    if (_unit != null) _lostUnit = null;
                  }
                }),
              ),
            if (substance != null && route != null) ...[
              _Section(title: l10n.logDoseLabel),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(l10n.logUnknownDose),
                value: _unknownDose,
                // An unknown dose is counted in no unit, so none is stored
                // with it; the unit is kept for when the count is back.
                onChanged: (value) => setState(() {
                  _unknownDose = value;
                }),
              ),
              if (!_unknownDose) ...[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _dose,
                        style: FigureStyles.of(context).dose,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: InputDecoration(
                          labelText: l10n.logDoseLabel,
                          errorText: dose.doseError,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: DropdownButtonFormField<Object>(
                        // Another substance or route offers other units.
                        key: ValueKey(('unit', substance.ref, route.name)),
                        initialValue: unitUnknown ? null : customUnit ?? unit,
                        isExpanded: true,
                        decoration: InputDecoration(
                          labelText: l10n.logUnitLabel,
                        ),
                        items: [
                          for (final choice in choices)
                            DropdownMenuItem(
                              value: choice,
                              child: Text(choice),
                            ),
                          for (final option in offeredUnits)
                            DropdownMenuItem(
                              value: option,
                              child: Text(option.name),
                            ),
                        ],
                        onChanged: customUnitLoading
                            ? null
                            : (value) => setState(() {
                                _lostUnit = null;
                                if (value is CustomUnit) {
                                  _customUnitId = value.id;
                                } else {
                                  _customUnitId = null;
                                  _unit = value as String?;
                                }
                              }),
                      ),
                    ),
                  ],
                ),
                if (missingUnit != null)
                  _Notice(
                    text: l10n.logUnitNotOffered(missingUnit),
                    isError: true,
                  )
                else if (noUnit)
                  _Notice(text: l10n.logUnitChoose, isError: _hasNumber),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(l10n.logEstimate),
                  value: _estimate,
                  onChanged: (value) => setState(() => _estimate = value),
                ),
                if (_estimate)
                  TextField(
                    controller: _deviation,
                    style: FigureStyles.of(context).dose,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: InputDecoration(
                      labelText: l10n.logDeviationLabel,
                      errorText: dose.deviationError,
                    ),
                  ),
                if (customUnit != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    dose.amount == null
                        ? l10n.logCustomUnitUnknown(customUnit.name)
                        : l10n.logCustomUnitEquals(
                            formatDose(l10n, dose.amount!),
                            baseUnit!,
                          ),
                    style: FigureStyles.of(context).time,
                  ),
                ],
              ],
              const SizedBox(height: 8),
              if (classification != null)
                DoseClassView(
                  classification: classification,
                  units: doseUnits,
                  datasetUnits: ranges?.units,
                ),
              const SizedBox(height: 8),
              DoseRangesView(ranges: ranges),
            ],
            _Section(title: l10n.logTimeTitle),
            ListTile(
              contentPadding: EdgeInsets.zero,
              minTileHeight: 48,
              title: Text(l10n.logStartLabel),
              subtitle: Text(
                _timeChosen ? timeText(_start) : l10n.redoseChooseTime,
                style: FigureStyles.of(context).time,
              ),
              trailing: const Icon(Icons.edit_calendar_outlined),
              onTap: () async {
                final picked = await _pickDateTime(_start);
                if (picked != null) {
                  setState(() {
                    _start = picked;
                    _timeChosen = true;
                    _startSuggested = false;
                  });
                }
              },
            ),
            if (widget.markingTaken)
              _Notice(text: l10n.redoseMarkTakenRangeNotice),
            if (suggestionBlocked)
              _Notice(text: l10n.redoseNoTimeSkippedRows(skippedRows)),
            if (redoseOf != null && suggestion != null) ...[
              _Notice(text: _suggestionText(l10n, suggestion)),
              if (suggestion is SuggestedRedoseTime)
                _Notice(text: l10n.redoseEstimateNote),
              if (suggestedAt != null &&
                  _timeChosen &&
                  _whole(startUtc).isBefore(suggestedAt))
                _Notice(text: l10n.redoseEarlierThanSuggested, isError: true),
            ],
            if (_end == null) ...[
              // An end needs a start first.
              if (_timeChosen)
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton.icon(
                    icon: const Icon(Icons.add),
                    label: Text(l10n.logAddEnd),
                    onPressed: () => setState(() => _end = _start),
                  ),
                ),
            ] else ...[
              ListTile(
                contentPadding: EdgeInsets.zero,
                minTileHeight: 48,
                title: Text(l10n.logEndLabel),
                subtitle: Text(
                  timeText(_end!),
                  style: FigureStyles.of(context).time,
                ),
                trailing: const Icon(Icons.edit_calendar_outlined),
                onTap: () async {
                  final picked = await _pickDateTime(_end!);
                  if (picked != null) setState(() => _end = picked);
                },
              ),
              Wrap(
                spacing: 8,
                children: [
                  TextButton.icon(
                    icon: const Icon(Icons.close),
                    label: Text(l10n.logRemoveEnd),
                    onPressed: () => setState(() => _end = null),
                  ),
                  if (running)
                    TextButton.icon(
                      icon: const Icon(Icons.stop_circle_outlined),
                      label: Text(l10n.logEndNow),
                      onPressed: () => setState(() => _end = now.toLocal()),
                    ),
                ],
              ),
            ],
            if (endBeforeStart)
              _Notice(text: l10n.logEndBeforeStart, isError: true),
            if (futureTaken)
              _Notice(text: l10n.experienceEditFutureTaken, isError: true)
            else if (redoseOf == null) ...[
              if (running) _Notice(text: l10n.logRunningRange),
              if (future && !running) _Notice(text: l10n.logFutureOnlyPlanned),
            ],
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(l10n.logPlanned),
              value: planned,
              // Turning a planned dose into a real one is UC-04's.
              onChanged: future || editing != null || redoseOf != null
                  ? null
                  : (value) => setState(() => _planned = value),
            ),
            // Only a dose of the user's own that is still to come is reminded.
            if (planned && _timeChosen && startUtc.isAfter(now))
              ValueListenableBuilder(
                valueListenable: _consumer,
                builder: (context, consumer, child) =>
                    consumer.text.trim().isEmpty
                    ? child!
                    : const SizedBox.shrink(),
                child: const PlannedDoseSwitch(),
              ),
            if (zone?.isFallback ?? false)
              _Notice(
                text: editing == null
                    ? l10n.logZoneFallback
                    : l10n.experienceEditZoneFallback(editing.zoneId),
              ),
            // A fallback zone is not the device's: the notice above covers it.
            if (editing != null &&
                zone != null &&
                !zone.isFallback &&
                zone.id != editing.zoneId)
              _Notice(
                text: l10n.experienceEditDeviceZone(zone.id, editing.zoneId),
              ),
            if (redoseOf != null) ...[
              _Section(title: l10n.logExperienceTitle),
              Text(l10n.redoseSameExperience, style: theme.textTheme.bodyLarge),
            ] else if (editing == null) ...[
              _Section(title: l10n.logExperienceTitle),
              if (assignment != null)
                Semantics(
                  liveRegion: true,
                  child: Text(switch (assignment) {
                    ExistingExperience(:final experienceId) =>
                      l10n.logJoinsExperience(
                        [
                              for (final e in experiences)
                                if (e.id == experienceId)
                                  _experienceLabel(material, l10n, e),
                            ].firstOrNull ??
                            l10n.logExperienceUnnamed,
                      ),
                    NewExperience() => l10n.logNewExperience,
                  }, style: theme.textTheme.bodyLarge),
                ),
              if (windowRead.hasError)
                _Notice(text: l10n.logGroupingUnavailable, isError: true)
              else if (windowSetting?.source == SettingSource.invalid)
                _Notice(text: l10n.logGroupingDefault),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: _experienceChoice,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: l10n.logExperienceChoose,
                ),
                items: [
                  DropdownMenuItem(
                    value: _automatic,
                    child: Text(l10n.logExperienceAutomatic),
                  ),
                  DropdownMenuItem(
                    value: _forceNew,
                    child: Text(l10n.logExperienceForceNew),
                  ),
                  for (final experience in pickable)
                    DropdownMenuItem(
                      value: experience.id,
                      child: Text(
                        _experienceLabel(material, l10n, experience),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (value) =>
                    setState(() => _experienceChoice = value ?? _automatic),
              ),
            ],
            _Section(title: l10n.logDetailsTitle),
            TextField(
              controller: _consumer,
              // A redose is for the same person.
              enabled: redoseOf == null,
              decoration: InputDecoration(
                labelText: l10n.logConsumerLabel,
                helperText: l10n.logConsumerHelper,
                helperMaxLines: 3,
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String?>(
              initialValue: _stomach,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: l10n.logStomachLabel,
                helperText: l10n.logStomachHelper,
                helperMaxLines: 8,
              ),
              items: [
                for (final level in {
                  null,
                  ...stomachLevels,
                  // A word of another version of the app is offered too.
                  editing?.stomach,
                })
                  DropdownMenuItem(
                    value: level,
                    child: Text(
                      stomachLabel(l10n, level) ?? l10n.logStomachNotGiven,
                    ),
                  ),
              ],
              onChanged: (level) => setState(() => _stomach = level),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _notes,
              minLines: 2,
              maxLines: 6,
              decoration: InputDecoration(labelText: l10n.logNotesLabel),
            ),
            if (substance != null)
              SubstanceColorTile(
                substanceRef: substance.ref,
                picked: _color,
                onPicked: (color) => setState(() => _color = color),
              ),
            if (journalFailed)
              _Notice(text: l10n.logJournalUnavailable, isError: true),
            if (customRead.hasError)
              _Notice(text: l10n.logCustomSubstancesUnavailable, isError: true),
            if (skippedRows > 0)
              _Notice(text: l10n.logJournalSkippedRows(skippedRows)),
            if (_error case final error?) _Notice(text: error, isError: true),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: canSave
                  ? () => _save(
                      dataset: dataset,
                      substance: substance,
                      custom: custom,
                      ingestions: ingestions,
                      companions: companions,
                      zoneId: zone.id,
                      dose: dose,
                      doseUnits: doseUnits,
                      customUnit: customUnit,
                      planned: planned,
                      override: override,
                    )
                  : null,
              child: Text(editing == null ? l10n.logSave : l10n.experienceSave),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _save({
    required SubstanceDataset dataset,
    required LogSubstance substance,
    required List<CustomSubstance> custom,
    required List<Ingestion> ingestions,
    required List<String> companions,
    required String zoneId,
    required _DoseState dose,
    required String doseUnits,
    required CustomUnit? customUnit,
    required bool planned,
    required GroupingOverride? override,
  }) async {
    final l10n = AppLocalizations.of(context);
    final editing = widget.editing;
    final names = {
      // One just added may not be in the list yet, and without its name the
      // check would miss what the catalog lists for it.
      if (substance.custom case final own?) own.id: own.name,
      for (final s in custom) s.id: s.name,
    };
    String nameOf(String ref) => names[ref] ?? ref;
    final startAt = _whole(_start.toUtc());
    final check = LoggingCheck.run(
      index: InteractionIndex(dataset, customNames: names),
      substanceRef: substance.ref,
      at: startAt,
      // An edited ingestion is checked against the others, not itself.
      ingestions: [
        for (final other in ingestions)
          if (other.id != editing?.id) other,
      ],
      consumerName: normalizeConsumerName(_consumer.text, companions),
    );
    if (check.entries.isNotEmpty) {
      final proceed = await showInteractionWarning(
        context,
        check: check,
        nameOf: nameOf,
      );
      if (!proceed || !mounted) return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final repository = ref.read(ingestionRepositoryProvider);
    final messenger = ScaffoldMessenger.of(context);
    try {
      if (editing != null) {
        final consumer = _consumer.text.trim();
        final change = await repository.edit(
          Ingestion(
            id: editing.id,
            experienceId: editing.experienceId,
            substanceRef: substance.ref,
            route: _route!,
            units: doseUnits,
            startAt: startAt,
            endAt: _end == null ? null : _whole(_end!.toUtc()),
            zoneId: editing.zoneId,
            dose: dose.typed,
            isEstimate: dose.typed != null && _estimate,
            estimateDeviation: dose.typed == null ? null : dose.typedDeviation,
            stomach: _stomach,
            consumerName: consumer.isEmpty ? null : _consumer.text,
            notes: _notes.text,
            isPlanned: planned,
            customUnitId: customUnit?.id,
          ),
          colorArgb: _color?.argb,
        );
        leaveOwnRoute(change);
        return;
      }
      final logged = await repository.log(
        IngestionDraft(
          substanceRef: substance.ref,
          route: _route!,
          units: doseUnits,
          startAt: startAt,
          endAt: _end == null ? null : _whole(_end!.toUtc()),
          zoneId: zoneId,
          dose: dose.typed,
          isEstimate: dose.typed != null && _estimate,
          estimateDeviation: dose.typed == null ? null : dose.typedDeviation,
          stomach: _stomach,
          consumerName: _consumer.text,
          notes: _notes.text,
          isPlanned: planned,
          customUnitId: customUnit?.id,
        ),
        override: override,
        colorArgb: _color?.argb,
      );
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            widget.redoseOf == null ? l10n.logSaved : l10n.redosePlanned,
          ),
          duration: undoDuration,
          persist: false,
          action: SnackBarAction(
            label: l10n.logUndo,
            onPressed: () => _undo(repository, messenger, l10n, logged),
          ),
        ),
      );
      leaveOwnRoute(logged);
    } on JournalException catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = switch (error) {
          FutureIngestionNotPlanned() => l10n.logFutureOnlyPlanned,
          CustomUnitInUse() => l10n.logCustomUnitInUse,
          RecordNotFound(table: JournalTable.customSubstance) =>
            l10n.settingsUnitSubstanceGone,
          _ => l10n.logSaveFailed,
        };
      });
    } on Object catch (_) {
      // Any other failure: the form stays open and says nothing was logged
      // (the repository writes in one transaction).
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = l10n.logSaveFailed;
      });
    }
  }
}

/// Says where the suggested time of a planned redose comes from, or why
/// there is none.
String _suggestionText(AppLocalizations l10n, RedoseSuggestion suggestion) =>
    switch (suggestion) {
      SuggestedRedoseTime(:final basis) => switch (basis) {
        RedoseBasis.offset => l10n.redoseSuggestedOffset,
        RedoseBasis.total => l10n.redoseSuggestedTotal,
        RedoseBasis.now => l10n.redoseSuggestedNow,
      },
      NoRedoseTime(:final reason) => switch (reason) {
        RedoseGap.noEarlierDose => l10n.redoseNoTimeNoEarlierDose,
        RedoseGap.noRouteData => l10n.redoseNoTimeNoRouteData,
        RedoseGap.noDurationData => l10n.redoseNoTimeNoDurations,
        RedoseGap.incompleteDurationData => l10n.redoseNoTimeIncomplete,
      },
    };

/// Undoes [logged]: deletes the ingestion and, when this log created it, its
/// experience. The form is closed by then, so a snackbar tells the outcome:
/// done; not done, because the ingestion is now the last of an experience
/// this log did not create (emptying it needs the journal's confirmation);
/// already done, when the ingestion was deleted meanwhile; or failed, which
/// leaves the ingestion logged where the journal shows it.
Future<void> _undo(
  IngestionRepository repository,
  ScaffoldMessengerState messenger,
  AppLocalizations l10n,
  LoggedIngestion logged,
) async {
  String message;
  try {
    final change = await repository.delete(
      logged.ingestion.id,
      deleteEmptiedExperience: logged.createdExperience,
    );
    message = switch (change) {
      IngestionChangeApplied() => l10n.logUndone,
      NeedsEmptiedExperienceConfirmation() => l10n.logUndoNeedsJournal,
    };
  } on RecordNotFound catch (_) {
    // Deleted meanwhile (from the experience screen, say): nothing is left
    // to undo, which is not a failure.
    message = l10n.logUndoAlreadyRemoved;
  } on Object catch (_) {
    message = l10n.logUndoFailed;
  }
  messenger.showSnackBar(SnackBar(content: Text(message), persist: false));
}

/// [at] truncated to whole milliseconds, the precision of the database.
DateTime _whole(DateTime at) =>
    DateTime.fromMillisecondsSinceEpoch(at.millisecondsSinceEpoch, isUtc: true);

/// The dose fields as typed, read and resolved.
final class _DoseState {
  const new({
    required this.typed,
    required this.typedDeviation,
    required this.amount,
    required this.deviation,
    required this.showsClass,
    required this.isComplete,
    this.doseError,
    this.deviationError,
  });

  factory of({
    required AppLocalizations l10n,
    required String doseText,
    required String deviationText,
    required bool unknown,
    required bool estimate,
    required CustomUnit? customUnit,
    double? storedDose,
    double? storedDeviation,
  }) {
    if (unknown) {
      return const _DoseState(
        typed: null,
        typedDeviation: null,
        amount: null,
        deviation: null,
        showsClass: true,
        isComplete: true,
      );
    }
    // A stored value whose text is unchanged is kept as stored.
    final input = storedDose != null
        ? DoseTextValue(storedDose)
        : parseDoseText(doseText);
    final deviationInput = !estimate
        ? const DoseTextEmpty()
        : storedDeviation != null
        ? DoseTextValue(storedDeviation)
        : parseDoseText(deviationText);
    final deviationError = deviationInput is DoseTextInvalid
        ? _inputError(l10n, deviationInput.error)
        : null;
    final typedDeviation = deviationInput is DoseTextValue
        ? deviationInput.value
        : null;
    switch (input) {
      case DoseTextEmpty():
        return _DoseState(
          typed: null,
          typedDeviation: null,
          amount: null,
          deviation: null,
          showsClass: false,
          isComplete: false,
          deviationError: deviationError,
        );
      case DoseTextInvalid(:final error):
        return _DoseState(
          typed: null,
          typedDeviation: null,
          amount: null,
          deviation: null,
          showsClass: false,
          isComplete: false,
          doseError: _inputError(l10n, error),
          deviationError: deviationError,
        );
      case DoseTextValue(:final value):
        final resolved = customUnit == null
            ? CustomUnitDose(amount: value, deviation: typedDeviation)
            : resolveCustomUnitDose(
                count: value,
                unit: customUnit,
                countIsEstimate: estimate,
                countDeviation: typedDeviation,
              );
        return _DoseState(
          typed: value,
          typedDeviation: typedDeviation,
          amount: resolved.amount,
          deviation: resolved.deviation,
          showsClass: true,
          isComplete: deviationError == null,
          deviationError: deviationError,
        );
    }
  }

  /// Why a typed number is refused, in words.
  static String _inputError(AppLocalizations l10n, DoseTextError error) {
    final separator = l10n.logDecimalSeparator;
    return switch (error) {
      DoseTextError.notANumber => l10n.logDoseInvalid(separator),
      DoseTextError.ambiguous => l10n.logDoseAmbiguous(separator),
      DoseTextError.tooPrecise => l10n.logDoseTooPrecise(
        maxDoseSignificantDigits,
      ),
      DoseTextError.outOfRange || DoseTextError.zero => l10n.logDoseOutOfRange(
        formatDose(l10n, minTypedDose),
        formatDose(l10n, maxTypedDose),
      ),
    };
  }

  /// The dose as typed (a count of custom units), null when unknown.
  final double? typed;

  /// The deviation as typed, in the typed unit.
  final double? typedDeviation;

  /// The dose to classify, in the base unit for a custom unit.
  final double? amount;

  /// Its deviation, in the same unit.
  final double? deviation;

  /// Whether a class or its absence is shown.
  final bool showsClass;

  /// Whether the dose can be saved.
  final bool isComplete;

  /// The error of the dose field.
  final String? doseError;

  /// The error of the deviation field.
  final String? deviationError;
}

class _Section extends StatelessWidget {
  const new({required this.title});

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

class _Notice extends StatelessWidget {
  const new({required this.text, this.isError = false});

  final String text;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = isError
        ? theme.colorScheme.error
        : theme.colorScheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Semantics(
        liveRegion: true,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              isError ? Icons.error_outline : Icons.info_outline,
              color: color,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                text,
                style: theme.textTheme.bodyMedium!.copyWith(color: color),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
