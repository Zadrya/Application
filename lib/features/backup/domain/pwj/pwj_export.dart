// SPDX-License-Identifier: GPL-3.0-or-later

/// A PsychonautWiki Journal v11.11 export as v11.11 reads it
/// (docs/pwj-export-format.md): one value type per serialized class, field
/// for field, with the defaults applied. `readPwjExport` builds it; the
/// mapping into Zadrya's records is `mapPwjExport`.
library;

import 'package:meta/meta.dart';
import 'package:zadrya/features/backup/domain/pwj/pwj_color.dart';
import 'package:zadrya/features/dataset/domain/models/substance_dataset.dart';
import 'package:zadrya/features/journal/domain/models/shulgin_rating.dart';

/// `StomachFullness`, written as its `serialized` text.
enum PwjStomachFullness {
  /// `EMPTY`.
  empty('EMPTY', 'empty'),

  /// `QUARTERFULL`.
  quarterFull('QUARTERFULL', 'quarter_full'),

  /// `HALFFULL`.
  halfFull('HALFFULL', 'half_full'),

  /// `FULL`.
  full('FULL', 'full'),

  /// `VERYFULL`.
  veryFull('VERYFULL', 'very_full');

  new(this.serialized, this.storedName);

  /// The text v11.11 writes and reads, compared exactly.
  final String serialized;

  /// The value Zadrya stores in `ingestion.stomach`
  /// (docs/adr/0042-pwj-import-mapping.md, Ingestions).
  final String storedName;

  /// The fullness written as [text], or null when v11.11 refuses it.
  static PwjStomachFullness? parse(String text) {
    for (final value in values) {
      if (value.serialized == text) return value;
    }
    return null;
  }
}

/// `ShulginRatingOption` raw values, in scale order, as Zadrya's options.
const pwjRatingOptions = <String, ShulginOption>{
  'minus': ShulginOption.minus,
  'plusMinus': ShulginOption.plusMinus,
  'plus': ShulginOption.plus,
  'twoPlus': ShulginOption.twoPlus,
  'threePlus': ShulginOption.threePlus,
  'fourPlus': ShulginOption.fourPlus,
};

/// The route written as the constant [name] (`ORAL`), or null when v11.11
/// does not know it. The eleven constants are Zadrya's dataset routes in
/// upper case.
AdministrationRoute? parsePwjRoute(String name) {
  for (final route in AdministrationRoute.values) {
    if (route.name.toUpperCase() == name) return route;
  }
  return null;
}

/// `JournalExport`.
@immutable
final class PwjExport {
  /// Creates an export.
  const new({
    this.experiences = const [],
    this.substanceCompanions = const [],
    this.customSubstances = const [],
    this.customUnits = const [],
  });

  /// Experiences, in file order.
  final List<PwjExperience> experiences;

  /// Substance colors.
  final List<PwjSubstanceCompanion> substanceCompanions;

  /// Custom substances.
  final List<PwjCustomSubstance> customSubstances;

  /// Custom units.
  final List<PwjCustomUnit> customUnits;
}

/// `ExperienceSerializable`.
@immutable
final class PwjExperience {
  /// Creates an experience.
  const new({
    required this.title,
    required this.text,
    required this.sortDate,
    this.creationDate,
    this.isFavorite = false,
    this.ingestions = const [],
    this.location,
    this.ratings = const [],
    this.timedNotes = const [],
  });

  /// The title.
  final String title;

  /// The notes.
  final String text;

  /// When it was created, UTC; null when left out (v11.11 would take the
  /// time of reading).
  final DateTime? creationDate;

  /// The sort date v11.11 set once, UTC.
  final DateTime sortDate;

  /// Whether it is a favorite.
  final bool isFavorite;

  /// Its ingestions, in row order.
  final List<PwjIngestion> ingestions;

  /// Its location, null when none.
  final PwjLocation? location;

  /// Its ratings.
  final List<PwjRating> ratings;

  /// Its timed notes.
  final List<PwjTimedNote> timedNotes;
}

/// `IngestionSerializable`.
@immutable
final class PwjIngestion {
  /// Creates an ingestion.
  const new({
    required this.substanceName,
    required this.time,
    required this.endTime,
    required this.administrationRoute,
    required this.isDoseAnEstimate,
    this.creationDate,
    this.dose,
    this.estimatedDoseStandardDeviation,
    this.units,
    this.notes,
    this.stomachFullness,
    this.consumerName,
    this.customUnitId,
  });

  /// A catalog substance's name or a custom substance's name.
  final String substanceName;

  /// The start, UTC.
  final DateTime time;

  /// The end of a time range, UTC, null for a single time.
  final DateTime? endTime;

  /// When it was logged, UTC, null when the row has none.
  final DateTime? creationDate;

  /// The route.
  final AdministrationRoute administrationRoute;

  /// The dose, or the count of custom units; null when unknown.
  final double? dose;

  /// Whether [dose] is an estimate.
  final bool isDoseAnEstimate;

  /// The standard deviation of an estimate.
  final double? estimatedDoseStandardDeviation;

  /// The unit of [dose]; with [customUnitId], the custom unit's own unit.
  final String? units;

  /// Notes.
  final String? notes;

  /// Stomach fullness.
  final PwjStomachFullness? stomachFullness;

  /// A companion's name, null for the user.
  final String? consumerName;

  /// The id of a [PwjCustomUnit], which may match none.
  final int? customUnitId;
}

/// `RatingSerializable`.
@immutable
final class PwjRating {
  /// Creates a rating.
  const new({required this.option, this.time, this.creationDate});

  /// The option; an unknown raw value reads as [ShulginOption.fourPlus], as
  /// in v11.11.
  final ShulginOption option;

  /// When it applies, UTC; null for the experience's overall rating.
  final DateTime? time;

  /// When it was created, UTC, null when the row has none.
  final DateTime? creationDate;
}

/// `TimedNoteSerializable`.
@immutable
final class PwjTimedNote {
  /// Creates a note.
  const new({
    required this.creationDate,
    required this.time,
    required this.note,
    required this.color,
    required this.isPartOfTimeline,
  });

  /// When it was created, UTC.
  final DateTime creationDate;

  /// When it applies, UTC.
  final DateTime time;

  /// The text.
  final String note;

  /// Its color.
  final PwjColor color;

  /// Whether it is drawn on the timeline.
  final bool isPartOfTimeline;
}

/// `LocationSerializable`.
@immutable
final class PwjLocation {
  /// Creates a location.
  const new({required this.name, this.latitude, this.longitude});

  /// The place's name.
  final String name;

  /// Latitude, null when not set.
  final double? latitude;

  /// Longitude, null when not set.
  final double? longitude;
}

/// `SubstanceCompanion`: the color of a substance.
@immutable
final class PwjSubstanceCompanion {
  /// Creates a companion.
  const new({required this.substanceName, required this.color});

  /// The substance.
  final String substanceName;

  /// Its color.
  final PwjColor color;
}

/// `CustomSubstance`.
@immutable
final class PwjCustomSubstance {
  /// Creates a substance.
  const new({
    required this.name,
    required this.units,
    required this.description,
  });

  /// The name ingestions refer to it by.
  final String name;

  /// Its units.
  final String units;

  /// Its description.
  final String description;
}

/// `CustomUnitSerializable`.
@immutable
final class PwjCustomUnit {
  /// Creates a unit.
  const new({
    required this.substanceName,
    required this.name,
    required this.administrationRoute,
    required this.isEstimate,
    required this.isArchived,
    required this.unit,
    required this.unitPlural,
    required this.originalUnit,
    required this.note,
    this.id = 0,
    this.creationDate,
    this.dose,
    this.estimatedDoseStandardDeviation,
  });

  /// The id ingestions refer to it by.
  final int id;

  /// The substance.
  final String substanceName;

  /// The unit's label ("Pink rocket").
  final String name;

  /// When it was created, UTC; null when left out (v11.11 would take the
  /// time of reading).
  final DateTime? creationDate;

  /// The route it was made for.
  final AdministrationRoute administrationRoute;

  /// The dose of one unit in [originalUnit], null when unknown.
  final double? dose;

  /// The standard deviation of [dose].
  final double? estimatedDoseStandardDeviation;

  /// Whether [dose] is an estimate.
  final bool isEstimate;

  /// Hidden from new ingestions.
  final bool isArchived;

  /// The counted unit ("pill").
  final String unit;

  /// Its plural, null when v11.11 builds one.
  final String? unitPlural;

  /// The unit of [dose] ("mg").
  final String originalUnit;

  /// A note.
  final String note;
}
