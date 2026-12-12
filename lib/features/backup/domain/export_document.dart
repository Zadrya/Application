// SPDX-License-Identifier: GPL-3.0-or-later

/// The Zadrya export document of formatVersion 1, mirroring
/// docs/export/zadrya-export-v1.schema.json
/// (docs/adr/0040-export-file-layout-and-versioning.md, The document).
library;

import 'package:meta/meta.dart';
import 'package:zadrya/features/journal/domain/models/checks.dart';
import 'package:zadrya/features/journal/domain/models/custom_substance.dart';
import 'package:zadrya/features/journal/domain/models/custom_unit.dart';
import 'package:zadrya/features/journal/domain/models/experience.dart';
import 'package:zadrya/features/journal/domain/models/ingestion.dart';
import 'package:zadrya/features/journal/domain/models/shulgin_rating.dart';
import 'package:zadrya/features/journal/domain/models/timed_note.dart';

/// The newest `formatVersion` this app reads and the one it writes.
const currentExportFormatVersion = 1;

final _semver = RegExp(r'^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$');

/// The whole export: the user tables of schema v1 and the stored settings.
@immutable
final class ExportDocument {
  /// Creates the document. Throws an [ArgumentError] when [exportedAt] is
  /// not whole UTC milliseconds or a version is not `x.y.z`. The rules
  /// between records are checked by `checkExportRules`.
  new({
    required this.exportedAt,
    required this.appVersion,
    required this.datasetVersion,
    Iterable<ExportedExperience> experiences = const [],
    Iterable<CustomSubstance> customSubstances = const [],
    Iterable<CustomUnit> customUnits = const [],
    Iterable<ExportedSubstanceColor> substanceColors = const [],
    Iterable<ExportedReminder> reminders = const [],
    Map<String, Object?> settings = const {},
  }) : experiences = List.unmodifiable(experiences),
       customSubstances = List.unmodifiable(customSubstances),
       customUnits = List.unmodifiable(customUnits),
       substanceColors = List.unmodifiable(substanceColors),
       reminders = List.unmodifiable(reminders),
       settings = frozenJsonObject(settings) {
    checkInstant(exportedAt, 'exportedAt');
    _checkVersion(appVersion, 'appVersion');
    _checkVersion(datasetVersion, 'datasetVersion');
  }

  /// The version of the document format.
  int get formatVersion => currentExportFormatVersion;

  /// When the export was made, in UTC.
  final DateTime exportedAt;

  /// The version of the app that made it, `x.y.z`.
  final String appVersion;

  /// The version of the active substance dataset, `x.y.z`.
  final String datasetVersion;

  /// The experiences, each with its ingestions, ratings and timed notes.
  final List<ExportedExperience> experiences;

  /// The custom substances.
  final List<CustomSubstance> customSubstances;

  /// The custom units.
  final List<CustomUnit> customUnits;

  /// The substance colors.
  final List<ExportedSubstanceColor> substanceColors;

  /// The reminders.
  final List<ExportedReminder> reminders;

  /// The stored preferences, by `SettingKey.name`, as JSON values.
  final Map<String, Object?> settings;

  static void _checkVersion(String value, String name) {
    if (!_semver.hasMatch(value)) {
      throw ArgumentError.value(value, name, 'not x.y.z');
    }
  }

  @override
  bool operator ==(Object other) =>
      other is ExportDocument &&
      other.exportedAt == exportedAt &&
      other.appVersion == appVersion &&
      other.datasetVersion == datasetVersion &&
      _listEquals(other.experiences, experiences) &&
      _listEquals(other.customSubstances, customSubstances) &&
      _listEquals(other.customUnits, customUnits) &&
      _listEquals(other.substanceColors, substanceColors) &&
      _listEquals(other.reminders, reminders) &&
      jsonEquals(other.settings, settings);

  @override
  int get hashCode => Object.hash(
    exportedAt,
    appVersion,
    datasetVersion,
    Object.hashAll(experiences),
    Object.hashAll(customSubstances),
    Object.hashAll(customUnits),
    Object.hashAll(substanceColors),
    Object.hashAll(reminders),
    jsonHash(settings),
  );
}

/// An experience with the records nested in it.
@immutable
final class ExportedExperience {
  /// Creates the record. Throws an [ArgumentError] when an ingestion, rating
  /// or timed note belongs to another experience.
  new(
    this.experience, {
    Iterable<Ingestion> ingestions = const [],
    Iterable<ShulginRating> ratings = const [],
    Iterable<TimedNote> timedNotes = const [],
  }) : ingestions = List.unmodifiable(ingestions),
       ratings = List.unmodifiable(ratings),
       timedNotes = List.unmodifiable(timedNotes) {
    final id = experience.id;
    if (this.ingestions.any((i) => i.experienceId != id)) {
      throw ArgumentError.value(id, 'ingestions', 'of another experience');
    }
    if (this.ratings.any((r) => r.experienceId != id)) {
      throw ArgumentError.value(id, 'ratings', 'of another experience');
    }
    if (this.timedNotes.any((n) => n.experienceId != id)) {
      throw ArgumentError.value(id, 'timedNotes', 'of another experience');
    }
  }

  /// The experience.
  final Experience experience;

  /// Its ingestions.
  final List<Ingestion> ingestions;

  /// Its Shulgin ratings.
  final List<ShulginRating> ratings;

  /// Its timed notes.
  final List<TimedNote> timedNotes;

  @override
  bool operator ==(Object other) =>
      other is ExportedExperience &&
      other.experience == experience &&
      _listEquals(other.ingestions, ingestions) &&
      _listEquals(other.ratings, ratings) &&
      _listEquals(other.timedNotes, timedNotes);

  @override
  int get hashCode => Object.hash(
    experience,
    Object.hashAll(ingestions),
    Object.hashAll(ratings),
    Object.hashAll(timedNotes),
  );
}

/// A row of `substance_color`.
@immutable
final class ExportedSubstanceColor {
  /// Creates the record. Throws an [ArgumentError] when [substanceRef] is
  /// blank or [colorArgb] is not a 32-bit color.
  new({required this.substanceRef, required this.colorArgb}) {
    checkNotBlank(substanceRef, 'substanceRef');
    checkColor(colorArgb, 'colorArgb');
  }

  /// A canonical dataset name, or the id of a custom substance.
  final String substanceRef;

  /// The color, 0xAARRGGBB.
  final int colorArgb;

  @override
  bool operator ==(Object other) =>
      other is ExportedSubstanceColor &&
      other.substanceRef == substanceRef &&
      other.colorArgb == colorArgb;

  @override
  int get hashCode => Object.hash(substanceRef, colorArgb);
}

/// The kinds of `reminder.kind` in schema v1.
enum ReminderKind {
  /// Drink water.
  hydration,

  /// Take a supplement.
  supplement,

  /// A planned redose.
  redose,

  /// Too many uses in a period.
  frequency;

  /// The kind stored as [name], or null.
  static ReminderKind? parse(String name) {
    for (final kind in values) {
      if (kind.name == name) return kind;
    }
    return null;
  }
}

/// A row of `reminder`. Its schedule and parameters are JSON objects until
/// the reminders slice defines them (ADR 0040).
@immutable
final class ExportedReminder {
  /// Creates the record, keeping deep unmodifiable copies of [schedule] and
  /// [params]. Throws an [ArgumentError] when [id] is not a UUIDv7 or either
  /// object holds something that is not a JSON value.
  new({
    required this.id,
    required this.kind,
    required this.enabled,
    required Map<String, Object?> schedule,
    required Map<String, Object?> params,
  }) : schedule = frozenJsonObject(schedule),
       params = frozenJsonObject(params) {
    checkUuidV7(id, 'id');
  }

  /// UUIDv7.
  final String id;

  /// What it reminds of.
  final ReminderKind kind;

  /// Whether it fires.
  final bool enabled;

  /// When it fires.
  final Map<String, Object?> schedule;

  /// Kind-specific parameters.
  final Map<String, Object?> params;

  @override
  bool operator ==(Object other) =>
      other is ExportedReminder &&
      other.id == id &&
      other.kind == kind &&
      other.enabled == enabled &&
      jsonEquals(other.schedule, schedule) &&
      jsonEquals(other.params, params);

  @override
  int get hashCode =>
      Object.hash(id, kind, enabled, jsonHash(schedule), jsonHash(params));
}

bool _listEquals<T>(List<T> a, List<T> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// A deep unmodifiable copy of [object]. Throws an [ArgumentError] when it
/// holds anything other than null, a bool, a finite number, a string, a list
/// or a map with string keys.
Map<String, Object?> frozenJsonObject(Map<String, Object?> object) =>
    _frozen(object, 'object')! as Map<String, Object?>;

Object? _frozen(Object? value, String name) => switch (value) {
  null || bool() || String() || int() => value,
  final double d when d.isFinite => d,
  final List<Object?> list => List<Object?>.unmodifiable([
    for (final item in list) _frozen(item, name),
  ]),
  final Map<String, Object?> map => Map<String, Object?>.unmodifiable({
    for (final MapEntry(:key, :value) in map.entries) key: _frozen(value, name),
  }),
  _ => throw ArgumentError.value(value, name, 'not a JSON value'),
};

/// Whether two JSON values are equal: maps by their entries in any order,
/// lists item by item, numbers by value (`1 == 1.0`).
bool jsonEquals(Object? a, Object? b) => switch ((a, b)) {
  (final Map<String, Object?> x, final Map<String, Object?> y) =>
    x.length == y.length &&
        x.entries.every(
          (e) => y.containsKey(e.key) && jsonEquals(e.value, y[e.key]),
        ),
  (final List<Object?> x, final List<Object?> y) =>
    x.length == y.length &&
        [for (var i = 0; i < x.length; i++) i]
            .every((i) => jsonEquals(x[i], y[i])),
  _ => a == b,
};

/// A hash consistent with [jsonEquals].
int jsonHash(Object? value) => switch (value) {
  final Map<String, Object?> map => Object.hashAllUnordered([
    for (final MapEntry(:key, :value) in map.entries)
      Object.hash(key, jsonHash(value)),
  ]),
  final List<Object?> list => Object.hashAll(list.map(jsonHash)),
  final num n => n.toDouble().hashCode,
  _ => value.hashCode,
};
