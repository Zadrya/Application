// SPDX-License-Identifier: GPL-3.0-or-later

/// Maps a PsychonautWiki Journal v11.11 export into Zadrya's journal records
/// (UC-01, UC-12; docs/SPEC.md, Import flow, step 4), field by field as
/// docs/adr/0042-pwj-import-mapping.md decides. Pure: it writes nothing; the
/// merge or replace and the preview come later (S8, S9).
library;

import 'dart:convert';

import 'package:meta/meta.dart';
import 'package:zadrya/features/backup/domain/export_document.dart';
import 'package:zadrya/features/backup/domain/pwj/pwj_export.dart';
import 'package:zadrya/features/backup/domain/pwj/pwj_ids.dart';
import 'package:zadrya/features/backup/domain/pwj/pwj_reader.dart';
import 'package:zadrya/features/journal/domain/consumer_names.dart';
import 'package:zadrya/features/journal/domain/experience_grouping.dart';
import 'package:zadrya/features/journal/domain/logging_inputs.dart';
import 'package:zadrya/features/journal/domain/models/custom_substance.dart';
import 'package:zadrya/features/journal/domain/models/custom_unit.dart';
import 'package:zadrya/features/journal/domain/models/experience.dart';
import 'package:zadrya/features/journal/domain/models/ingestion.dart';
import 'package:zadrya/features/journal/domain/models/ingestion_route.dart';
import 'package:zadrya/features/journal/domain/models/shulgin_rating.dart';
import 'package:zadrya/features/journal/domain/models/timed_note.dart';

/// What the mapping needs from the active substance catalog.
abstract interface class PwjCatalog {
  /// The catalog's canonical name for a substance v11.11 named [name], or
  /// null when the catalog has none.
  String? canonicalName(String name);

  /// The dose units of every route of the catalog substance
  /// [canonicalName] that has doses, as `customUnitBaseUnit` takes them.
  Iterable<String> doseUnits(String canonicalName);
}

/// Something the mapping changed or could not keep as is, for the preview
/// and the tests. `PwjIssue.path` points into the file as the reader names it.
enum PwjIssueKind {
  /// The file has no time zone: every ingestion gets the zone the mapping
  /// was given. Reported once, when there is an ingestion.
  zoneAssumed,

  /// As [zoneAssumed], but the device's zone could not be read either, so
  /// every ingestion gets `UTC` (ADR 0026: never silently). Reported instead of
  /// [zoneAssumed].
  zoneUnknown,

  /// A dose of zero, stored as unknown; the value goes to the notes.
  zeroDose,

  /// A negative dose, stored as unknown; the value goes to the notes.
  negativeDose,

  /// A deviation without a dose, or a negative one: dropped, the value goes
  /// to the notes.
  deviationDropped,

  /// A deviation without the estimate flag: the dose is marked an estimate.
  deviationMadeEstimate,

  /// A time range ending before it starts: start and end are swapped.
  endBeforeStart,

  /// An ingestion after the moment of import: stored as planned (ADR 0026).
  futureIngestion,

  /// A custom unit id that matches no unit: the unit text is kept, the link
  /// dropped.
  staleCustomUnit,

  /// A custom unit of another substance: the unit text is kept, the link
  /// dropped.
  customUnitOfAnotherSubstance,

  /// A custom unit whose dose per unit is not in its substance's base unit,
  /// or is zero or negative: the dose per unit is unknown.
  customUnitDoseUnknown,

  /// A linked custom unit whose original unit is not its substance's base
  /// unit: the unit text is kept, the link dropped, so a linked row's
  /// `units` is always the base unit (ADR 0027).
  customUnitNotInBaseUnit,

  /// A custom unit's deviation: Zadrya keeps none per unit, so the unit is
  /// marked an estimate and the value is not kept.
  customUnitDeviationDropped,

  /// A second custom unit with an id already seen: left out.
  customUnitRepeated,

  /// A custom unit's note: Zadrya's custom unit has no notes, so it is not
  /// kept; the preview names it.
  customUnitNoteDropped,

  /// A second custom substance with a name already seen: left out.
  customSubstanceRepeated,

  /// A custom substance named like a catalog substance: its ingestions
  /// refer to the catalog substance.
  customSubstanceShadowed,

  /// An ingestion of a name the catalog does not have in that very spelling,
  /// custom substances included: the app has no dose or duration data for it.
  /// The interaction checks still resolve aliases and case (ADR 0019).
  substanceNotInCatalog,

  /// A second color for a substance, or a color of a blank name: left out.
  substanceColorSkipped,

  /// An experience without ingestions: it sorts by its v11.11 sort date.
  emptyExperience,

  /// An overall rating (no time): it goes to the experience's notes.
  overallRating,
}

/// One issue.
@immutable
final class PwjIssue {
  /// Creates the issue.
  const new(this.kind, this.path);

  /// What happened.
  final PwjIssueKind kind;

  /// Where in the file; empty for the whole file.
  final String path;

  @override
  bool operator ==(Object other) =>
      other is PwjIssue && other.kind == kind && other.path == path;

  @override
  int get hashCode => Object.hash(kind, path);

  @override
  String toString() => 'PwjIssue(${kind.name}, $path)';
}

/// A value Zadrya has no field for, to append to the notes of a record
/// (docs/SPEC.md, Import flow, step 4: "fields without an equivalent are
/// appended to the notes"). The writer words it through the localizations;
/// the domain has no user-visible text.
@immutable
sealed class PwjNoteAddition {
  const new();
}

/// The coordinates of an experience's location.
final class PwjCoordinates extends PwjNoteAddition {
  /// Creates the addition.
  const new({this.latitude, this.longitude});

  /// Latitude, null when not set.
  final double? latitude;

  /// Longitude, null when not set.
  final double? longitude;

  @override
  bool operator ==(Object other) =>
      other is PwjCoordinates &&
      other.latitude == latitude &&
      other.longitude == longitude;

  @override
  int get hashCode => Object.hash(latitude, longitude);
}

/// An overall rating of an experience, which has no time.
final class PwjOverallRating extends PwjNoteAddition {
  /// Creates the addition.
  const new(this.option);

  /// The rating.
  final ShulginOption option;

  @override
  bool operator ==(Object other) =>
      other is PwjOverallRating && other.option == option;

  @override
  int get hashCode => option.hashCode;
}

/// A dose of an ingestion that is stored as unknown (zero or negative).
final class PwjOriginalDose extends PwjNoteAddition {
  /// Creates the addition.
  const new(this.dose, this.units);

  /// The value in the file.
  final double dose;

  /// Its unit as the file gives it, empty when none.
  final String units;

  @override
  bool operator ==(Object other) =>
      other is PwjOriginalDose && other.dose == dose && other.units == units;

  @override
  int get hashCode => Object.hash(dose, units);
}

/// A deviation of an ingestion that is not stored.
final class PwjOriginalDeviation extends PwjNoteAddition {
  /// Creates the addition.
  const new(this.deviation, this.units);

  /// The value in the file.
  final double deviation;

  /// Its unit as the file gives it, empty when none.
  final String units;

  @override
  bool operator ==(Object other) =>
      other is PwjOriginalDeviation &&
      other.deviation == deviation &&
      other.units == units;

  @override
  int get hashCode => Object.hash(deviation, units);
}

/// The records of one export, ready for the merge or replace, in the
/// record types of the Zadrya export document (`ExportedExperience`,
/// `ExportedSubstanceColor`), so one import plan takes both formats. Not an
/// `ExportDocument`: a PsychonautWiki Journal file has no export time, app
/// or dataset version, reminders or settings to fill it with
/// (docs/adr/0042-pwj-import-mapping.md, Result).
@immutable
final class PwjMappedJournal {
  /// Creates the result.
  const new({
    this.experiences = const [],
    this.customSubstances = const [],
    this.customUnits = const [],
    this.substanceColors = const [],
    this.noteAdditions = const {},
    this.issues = const [],
  });

  /// Experiences with their ingestions, timed ratings and timed notes, in
  /// file order.
  final List<ExportedExperience> experiences;

  /// Custom substances.
  final List<CustomSubstance> customSubstances;

  /// Custom units.
  final List<CustomUnit> customUnits;

  /// Substance colors, one per substance ref, in file order.
  final List<ExportedSubstanceColor> substanceColors;

  /// Every ingestion, by experience in file order.
  Iterable<Ingestion> get ingestions =>
      experiences.expand((record) => record.ingestions);

  /// Every timed rating.
  Iterable<ShulginRating> get ratings =>
      experiences.expand((record) => record.ratings);

  /// Every timed note.
  Iterable<TimedNote> get timedNotes =>
      experiences.expand((record) => record.timedNotes);

  /// Experience or ingestion id to what to append to its notes, in order.
  final Map<String, List<PwjNoteAddition>> noteAdditions;

  /// What the mapping changed, in file order.
  final List<PwjIssue> issues;
}

/// The result of [mapPwjFile].
sealed class PwjImport {
  const new();
}

/// The file mapped.
final class PwjMapped extends PwjImport {
  /// Wraps [journal].
  const new(this.journal);

  /// The records.
  final PwjMappedJournal journal;
}

/// The file is refused by the reader.
final class PwjNotImported extends PwjImport {
  /// Wraps [refused].
  const new(this.refused);

  /// The refusal.
  final PwjRefused refused;
}

/// Reads [bytes] ([readPwjExport]) and maps them with the import's ids
/// ([PwjIds.import]).
PwjImport mapPwjFile(
  List<int> bytes, {
  required String zoneId,
  required DateTime importedAt,
  required PwjCatalog catalog,
  bool zoneIsFallback = false,
}) => switch (readPwjExport(bytes)) {
  PwjRefused refused => PwjNotImported(refused),
  PwjRead(:final export) => PwjMapped(
    mapPwjExport(
      export,
      zoneId: zoneId,
      importedAt: importedAt,
      ids: PwjIds.import(),
      catalog: catalog,
      zoneIsFallback: zoneIsFallback,
    ),
  ),
};

final _epoch = DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);

/// Maps [export]. [zoneId] is the zone every ingestion gets (the device's
/// zone at import; the file has none), [importedAt] the moment of import
/// (UTC, whole milliseconds), [ids] the id generator and [catalog] the
/// active catalog. [zoneIsFallback] says that the device's zone could not be
/// read and [zoneId] stands in for it.
PwjMappedJournal mapPwjExport(
  PwjExport export, {
  required String zoneId,
  required DateTime importedAt,
  required PwjIds ids,
  required PwjCatalog catalog,
  bool zoneIsFallback = false,
}) => _Mapper(
  zoneId,
  importedAt,
  ids,
  catalog,
  zoneIsFallback: zoneIsFallback,
).map(export);

final class _Mapper {
  new(
    this._zoneId,
    this._importedAt,
    this._ids,
    this._catalog, {
    required this._zoneIsFallback,
  });

  final String _zoneId;
  final bool _zoneIsFallback;
  final DateTime _importedAt;
  final PwjIds _ids;
  final PwjCatalog _catalog;

  final _issues = <PwjIssue>[];
  final _additions = <String, List<PwjNoteAddition>>{};
  final _customByName = <String, CustomSubstance>{};
  final _unitsByPwjId = <int, (PwjCustomUnit, CustomUnit, bool)>{};
  final _occurrences = <String, int>{};

  /// The id of the record whose key fields are [parts], and its key: the
  /// parts and how many records before it in the file had the same parts,
  /// as JSON (docs/adr/0042-pwj-import-mapping.md, Identifiers).
  ({String id, String key}) _id(List<Object?> parts, DateTime at) {
    final base = jsonEncode(parts);
    final occurrence = _occurrences[base] ?? 0;
    _occurrences[base] = occurrence + 1;
    final key = jsonEncode([...parts, occurrence]);
    return (id: _ids.id(key, at), key: key);
  }

  void _issue(PwjIssueKind kind, String path) =>
      _issues.add(PwjIssue(kind, path));

  void _add(String id, PwjNoteAddition addition) =>
      (_additions[id] ??= []).add(addition);

  /// The substance ref of [name]: the catalog's name first (a custom
  /// substance never hides the catalog's interactions), then a custom
  /// substance's id, else the name as written ("no data", UC-13).
  String _ref(String name) =>
      _catalog.canonicalName(name) ?? _customByName[name]?.id ?? name;

  PwjMappedJournal map(PwjExport export) {
    _customSubstances(export);
    final customUnits = _customUnits(export);
    final experiences = [
      for (var i = 0; i < export.experiences.length; i++)
        _experience(export.experiences[i], 'experiences[$i]'),
    ];
    if (experiences.any((record) => record.ingestions.isNotEmpty)) {
      final kind = _zoneIsFallback
          ? PwjIssueKind.zoneUnknown
          : PwjIssueKind.zoneAssumed;
      _issues.insert(0, PwjIssue(kind, ''));
    }
    return PwjMappedJournal(
      experiences: experiences,
      customSubstances: _customByName.values.toList(),
      customUnits: customUnits,
      substanceColors: _colors(export),
      noteAdditions: _additions,
      issues: _issues,
    );
  }

  void _customSubstances(PwjExport export) {
    for (var i = 0; i < export.customSubstances.length; i++) {
      final substance = export.customSubstances[i];
      final path = 'customSubstances[$i]';
      if (_customByName.containsKey(substance.name)) {
        _issue(PwjIssueKind.customSubstanceRepeated, path);
        continue;
      }
      if (_catalog.canonicalName(substance.name) != null) {
        _issue(PwjIssueKind.customSubstanceShadowed, path);
      }
      _customByName[substance.name] = CustomSubstance(
        // No instant of its own: time bits 0, so the id never moves.
        id: _id(['customSubstance', substance.name], _epoch).id,
        name: substance.name,
        units: substance.units,
        description: substance.description,
      );
    }
  }

  List<CustomUnit> _customUnits(PwjExport export) {
    final mapped = <CustomUnit>[];
    for (var i = 0; i < export.customUnits.length; i++) {
      final unit = export.customUnits[i];
      final path = 'customUnits[$i]';
      if (_unitsByPwjId.containsKey(unit.id)) {
        _issue(PwjIssueKind.customUnitRepeated, path);
        continue;
      }
      final ref = _ref(unit.substanceName);
      final custom = _customByName[unit.substanceName];
      final canonical = _catalog.canonicalName(unit.substanceName);
      final base = customUnitBaseUnit(
        customSubstanceUnits: canonical == null ? custom?.units : null,
        catalogDoseUnits: canonical == null
            ? const []
            : _catalog.doseUnits(canonical),
      );
      final inBaseUnit = base != null && base == unit.originalUnit;
      var perUnit = unit.dose;
      if (perUnit != null && (perUnit <= 0 || !inBaseUnit)) {
        _issue(PwjIssueKind.customUnitDoseUnknown, path);
        perUnit = null;
      }
      if (unit.estimatedDoseStandardDeviation != null) {
        _issue(PwjIssueKind.customUnitDeviationDropped, path);
      }
      final value = CustomUnit(
        id: _id([
          'customUnit',
          unit.id,
          unit.creationDate?.millisecondsSinceEpoch,
        ], unit.creationDate ?? _epoch).id,
        substanceRef: ref,
        name: unit.name,
        unit: unit.unit,
        createdAt: unit.creationDate ?? _importedAt,
        dosePerUnit: perUnit,
        isEstimate:
            unit.isEstimate || unit.estimatedDoseStandardDeviation != null,
        archived: unit.isArchived,
      );
      if (unit.note.trim().isNotEmpty) {
        _issue(PwjIssueKind.customUnitNoteDropped, path);
      }
      _unitsByPwjId[unit.id] = (unit, value, inBaseUnit);
      mapped.add(value);
    }
    return mapped;
  }

  ExportedExperience _experience(PwjExperience source, String path) {
    final createdAt = source.creationDate ?? source.sortDate;
    final (:id, key: experienceKey) = _id([
      'experience',
      source.creationDate?.millisecondsSinceEpoch,
      source.sortDate.millisecondsSinceEpoch,
    ], createdAt);
    final mine = [
      for (var j = 0; j < source.ingestions.length; j++)
        _ingestion(
          source.ingestions[j],
          '$path.ingestions[$j]',
          id,
          experienceKey,
        ),
    ];
    var sortAt = experienceSortAt(mine);
    if (sortAt == null) {
      _issue(PwjIssueKind.emptyExperience, path);
      sortAt = source.sortDate;
    }
    if (source.location case PwjLocation(:final latitude, :final longitude)
        when latitude != null || longitude != null) {
      _add(id, PwjCoordinates(latitude: latitude, longitude: longitude));
    }
    final ratings = <ShulginRating>[];
    final notes = <TimedNote>[];
    for (var j = 0; j < source.ratings.length; j++) {
      final rating = source.ratings[j];
      final at = rating.time;
      if (at == null) {
        _issue(PwjIssueKind.overallRating, '$path.ratings[$j]');
        _add(id, PwjOverallRating(rating.option));
        continue;
      }
      ratings.add(
        ShulginRating(
          id: _id([
            'rating',
            experienceKey,
            // The creation date never changes; time and option only key a
            // rating that has none.
            ?rating.creationDate?.millisecondsSinceEpoch,
            if (rating.creationDate == null) ...[
              at.millisecondsSinceEpoch,
              rating.option.name,
            ],
          ], rating.creationDate ?? at).id,
          experienceId: id,
          at: at,
          option: rating.option,
        ),
      );
    }
    for (var j = 0; j < source.timedNotes.length; j++) {
      final note = source.timedNotes[j];
      notes.add(
        TimedNote(
          id: _id([
            'timedNote',
            experienceKey,
            note.creationDate.millisecondsSinceEpoch,
          ], note.creationDate).id,
          experienceId: id,
          at: note.time,
          text: note.note,
          colorArgb: note.color.argb,
          showInTimeline: note.isPartOfTimeline,
        ),
      );
    }
    return ExportedExperience(
      Experience(
        id: id,
        createdAt: createdAt,
        sortAt: sortAt,
        title: source.title,
        locationText: source.location?.name ?? '',
        notes: source.text,
        isFavorite: source.isFavorite,
      ),
      ingestions: mine,
      ratings: ratings,
      timedNotes: notes,
    );
  }

  Ingestion _ingestion(
    PwjIngestion source,
    String path,
    String experienceId,
    String experienceKey,
  ) {
    var start = source.time;
    var end = source.endTime;
    if (end != null && end.isBefore(start)) {
      _issue(PwjIssueKind.endBeforeStart, path);
      (start, end) = (end, start);
    }
    final id = _id([
      'ingestion',
      experienceKey,
      source.time.millisecondsSinceEpoch,
      source.substanceName,
      source.creationDate?.millisecondsSinceEpoch,
    ], start).id;

    var units = source.units ?? '';
    String? customUnitId;
    if (source.customUnitId case final pwjId?) {
      switch (_unitsByPwjId[pwjId]) {
        case null:
          _issue(PwjIssueKind.staleCustomUnit, path);
        case (final unit, _, _) when unit.substanceName != source.substanceName:
          _issue(PwjIssueKind.customUnitOfAnotherSubstance, path);
        case (_, _, false):
          _issue(PwjIssueKind.customUnitNotInBaseUnit, path);
        case (final unit, final mapped, true):
          units = unit.originalUnit;
          customUnitId = mapped.id;
      }
    }
    // The dose and the deviation in the file's own unit, for the notes.
    final fileUnits = source.units ?? '';

    var dose = source.dose;
    var isEstimate = source.isDoseAnEstimate;
    if (dose != null && dose <= 0) {
      _issue(
        dose == 0 ? PwjIssueKind.zeroDose : PwjIssueKind.negativeDose,
        path,
      );
      _add(id, PwjOriginalDose(dose, fileUnits));
      dose = null;
    }
    var deviation = source.estimatedDoseStandardDeviation;
    if (deviation != null) {
      if (deviation < 0 || dose == null) {
        _issue(PwjIssueKind.deviationDropped, path);
        _add(id, PwjOriginalDeviation(deviation, fileUnits));
        deviation = null;
      } else if (!isEstimate) {
        _issue(PwjIssueKind.deviationMadeEstimate, path);
        isEstimate = true;
      }
    }
    final isPlanned = start.isAfter(_importedAt);
    if (isPlanned) _issue(PwjIssueKind.futureIngestion, path);
    if (_catalog.canonicalName(source.substanceName) == null) {
      _issue(PwjIssueKind.substanceNotInCatalog, path);
    }

    return Ingestion(
      id: id,
      experienceId: experienceId,
      substanceRef: _ref(source.substanceName),
      route: DatasetRoute(source.administrationRoute),
      units: units,
      startAt: start,
      endAt: end,
      zoneId: _zoneId,
      dose: dose,
      isEstimate: isEstimate,
      estimateDeviation: deviation,
      stomach: source.stomachFullness?.storedName,
      consumerName: cleanConsumerName(source.consumerName),
      notes: source.notes ?? '',
      isPlanned: isPlanned,
      customUnitId: customUnitId,
    );
  }

  List<ExportedSubstanceColor> _colors(PwjExport export) {
    final colors = <String, int>{};
    for (var i = 0; i < export.substanceCompanions.length; i++) {
      final companion = export.substanceCompanions[i];
      final name = companion.substanceName;
      final ref = name.trim().isEmpty ? null : _ref(name);
      if (ref == null || colors.containsKey(ref)) {
        _issue(PwjIssueKind.substanceColorSkipped, 'substanceCompanions[$i]');
        continue;
      }
      colors[ref] = companion.color.argb;
    }
    return [
      for (final MapEntry(:key, :value) in colors.entries)
        ExportedSubstanceColor(substanceRef: key, colorArgb: value),
    ];
  }
}
