// SPDX-License-Identifier: GPL-3.0-or-later

// Schema v1 of the local database, table by table as in docs/SPEC.md, "Local
// data model". Conventions, applied to every table:
//
// - Identifiers are UUIDv7 in canonical text form (UuidV7), checked by a
//   constraint (length, version and variant).
// - Instants are UTC milliseconds since the Unix epoch, in INTEGER columns
//   named `*_at`. The IANA zone of the logging time is stored next to the
//   ingestion's instants (`tz`), the only table the spec gives a zone.
// - Deletes are hard. Children of an experience go with it
//   (ON DELETE CASCADE); other references refuse the delete (RESTRICT).
// - Free text the user may leave empty is NOT NULL with an empty default;
//   NULL is kept for values where the spec gives it a meaning (an unknown
//   dose, "me" as consumer) or for optional numbers and instants.
// - Every table is STRICT, so SQLite rejects a value of the wrong type.
// - Enumerations the spec closes (reminder kind, dataset source, Shulgin
//   rating) are checked by constraints; open ones (route, stomach fullness,
//   units) come from the dataset and are plain text.
//
// docs/adr/0010-encrypted-database-and-schema-v1.md lists the choices the
// spec leaves open.

// Drift reads custom constraints only from string literals, so long checks
// are adjacent literals; and `check(column...)` refers to its own getter by
// design.
// ignore_for_file: no_adjacent_strings_in_list, recursive_getters

import 'package:drift/drift.dart';

/// An experience: a group of ingestions with its ratings and timed notes.
@TableIndex(name: 'experience_sort_at', columns: {#sortAt})
@DataClassName('ExperienceRow')
class Experiences extends Table {
  @override
  String get tableName => 'experience';

  @override
  bool get isStrict => true;

  /// UUIDv7.
  TextColumn get id => text()();

  @override
  Set<Column<Object>> get primaryKey => {id};

  /// The title, empty when the user gave none.
  TextColumn get title => text().withDefault(const Constant(''))();

  /// Free text location; there is no GPS.
  TextColumn get locationText => text().withDefault(const Constant(''))();

  /// Free text notes.
  TextColumn get notes => text().withDefault(const Constant(''))();

  /// Pinned on top of the journal.
  BoolColumn get isFavorite => boolean().withDefault(const Constant(false))();

  /// When the experience was created, UTC milliseconds.
  IntColumn get createdAt => integer()();

  /// The instant the journal sorts by, UTC milliseconds.
  IntColumn get sortAt => integer()();

  @override
  List<String> get customConstraints => [
    "CHECK (length(id) = 36 AND substr(id, 15, 1) = '7' "
        "AND substr(id, 20, 1) IN ('8', '9', 'a', 'b'))",
  ];
}

/// A custom unit of a substance, such as "one pill" of a known dose.
@DataClassName('CustomUnitRow')
class CustomUnits extends Table {
  @override
  String get tableName => 'custom_unit';

  @override
  bool get isStrict => true;

  /// UUIDv7.
  TextColumn get id => text()();

  @override
  Set<Column<Object>> get primaryKey => {id};

  /// Canonical substance name or custom substance id.
  TextColumn get substanceRef => text()();

  /// The unit's name, such as "blue pill".
  TextColumn get name => text()();

  /// The unit itself, such as "pill".
  TextColumn get unit => text()();

  /// The dose of one unit in the substance's units, null when unknown.
  RealColumn get dosePerUnit => real().nullable()();

  /// Whether [dosePerUnit] is an estimate.
  BoolColumn get isEstimate => boolean().withDefault(const Constant(false))();

  /// Hidden from new ingestions but kept for the ones that use it.
  BoolColumn get archived => boolean().withDefault(const Constant(false))();

  /// When the unit was created, UTC milliseconds.
  IntColumn get createdAt => integer()();

  @override
  List<String> get customConstraints => [
    "CHECK (length(id) = 36 AND substr(id, 15, 1) = '7' "
        "AND substr(id, 20, 1) IN ('8', '9', 'a', 'b'))",
  ];
}

/// One ingestion of a substance.
@TableIndex(name: 'ingestion_start_at', columns: {#startAt})
@TableIndex(
  name: 'ingestion_substance_ref_start_at',
  columns: {#substanceRef, #startAt},
)
@TableIndex(name: 'ingestion_consumer_name', columns: {#consumerName})
@TableIndex(name: 'ingestion_experience_id', columns: {#experienceId})
@DataClassName('IngestionRow')
class Ingestions extends Table {
  @override
  String get tableName => 'ingestion';

  @override
  bool get isStrict => true;

  /// UUIDv7.
  TextColumn get id => text()();

  @override
  Set<Column<Object>> get primaryKey => {id};

  /// The experience it belongs to; deleting the experience deletes it.
  TextColumn get experienceId =>
      text().references(Experiences, #id, onDelete: KeyAction.cascade)();

  /// Canonical substance name from the dataset, or a custom substance id.
  TextColumn get substanceRef => text()();

  /// Route of administration, as named in the dataset.
  TextColumn get route => text()();

  /// The dose, null when unknown.
  RealColumn get dose => real().nullable()();

  /// The unit of [dose].
  TextColumn get units => text()();

  /// Whether [dose] is an estimate.
  BoolColumn get isEstimate => boolean().withDefault(const Constant(false))();

  /// Standard deviation of an estimated dose, in [units].
  RealColumn get estimateDeviation => real().nullable()();

  /// When the ingestion started, UTC milliseconds.
  IntColumn get startAt => integer()();

  /// When a time-range ingestion ended, UTC milliseconds; null for a single
  /// instant.
  IntColumn get endAt => integer().nullable()();

  /// The IANA zone identifier at logging time, such as "Europe/Madrid".
  TextColumn get tz => text()();

  /// Stomach fullness, null when not given.
  TextColumn get stomach => text().nullable()();

  /// A named companion, or null for the user.
  TextColumn get consumerName => text().nullable()();

  /// Free text notes.
  TextColumn get notes => text().withDefault(const Constant(''))();

  /// A planned redose (UC-04), drawn dashed until it is turned into a real
  /// ingestion; only a planned ingestion may lie in the future (UC-02).
  BoolColumn get isPlanned => boolean().withDefault(const Constant(false))();

  /// The custom unit the dose is counted in, if any. A unit in use cannot be
  /// deleted (it is archived instead).
  TextColumn get customUnitId => text().nullable().references(
    CustomUnits,
    #id,
    onDelete: KeyAction.restrict,
  )();

  @override
  List<String> get customConstraints => [
    "CHECK (length(id) = 36 AND substr(id, 15, 1) = '7' "
        "AND substr(id, 20, 1) IN ('8', '9', 'a', 'b'))",
    'CHECK (end_at IS NULL OR end_at >= start_at)',
    'CHECK (estimate_deviation IS NULL OR estimate_deviation >= 0)',
    'CHECK (dose IS NULL OR dose >= 0)',
    'CHECK (length(tz) > 0)',
  ];
}

/// The stable color of a substance.
@DataClassName('SubstanceColorRow')
class SubstanceColors extends Table {
  @override
  String get tableName => 'substance_color';

  @override
  bool get isStrict => true;

  /// Canonical substance name or custom substance id.
  TextColumn get substanceRef => text()();

  /// The color as 0xAARRGGBB.
  IntColumn get colorArgb =>
      integer().check(colorArgb.isBetweenValues(0, 0xFFFFFFFF))();

  @override
  Set<Column<Object>> get primaryKey => {substanceRef};
}

/// A substance the user defined, referenced by `substance_ref`.
@DataClassName('CustomSubstanceRow')
class CustomSubstances extends Table {
  @override
  String get tableName => 'custom_substance';

  @override
  bool get isStrict => true;

  /// UUIDv7.
  TextColumn get id => text()();

  @override
  Set<Column<Object>> get primaryKey => {id};

  /// The substance's name.
  TextColumn get name => text()();

  /// Its default units, such as "mg".
  TextColumn get units => text()();

  /// Free text description.
  TextColumn get description => text().withDefault(const Constant(''))();

  @override
  List<String> get customConstraints => [
    "CHECK (length(id) = 36 AND substr(id, 15, 1) = '7' "
        "AND substr(id, 20, 1) IN ('8', '9', 'a', 'b'))",
  ];
}

/// A Shulgin rating of an experience at a given time.
@TableIndex(name: 'shulgin_rating_experience_id', columns: {#experienceId})
@DataClassName('ShulginRatingRow')
class ShulginRatings extends Table {
  @override
  String get tableName => 'shulgin_rating';

  @override
  bool get isStrict => true;

  /// UUIDv7.
  TextColumn get id => text()();

  @override
  Set<Column<Object>> get primaryKey => {id};

  /// The experience it belongs to; deleting the experience deletes it.
  TextColumn get experienceId =>
      text().references(Experiences, #id, onDelete: KeyAction.cascade)();

  /// When the rating applies, UTC milliseconds.
  IntColumn get at => integer()();

  /// The scale from minus to four plus.
  TextColumn get option => text()();

  @override
  List<String> get customConstraints => [
    "CHECK (length(id) = 36 AND substr(id, 15, 1) = '7' "
        "AND substr(id, 20, 1) IN ('8', '9', 'a', 'b'))",
    "CHECK (option IN ('minus', 'plus_minus', 'plus', 'two_plus', "
        "'three_plus', 'four_plus'))",
  ];
}

/// A timed note of an experience, shown as a marker on the timeline.
@TableIndex(name: 'timed_note_experience_id', columns: {#experienceId})
@DataClassName('TimedNoteRow')
class TimedNotes extends Table {
  @override
  String get tableName => 'timed_note';

  @override
  bool get isStrict => true;

  /// UUIDv7.
  TextColumn get id => text()();

  @override
  Set<Column<Object>> get primaryKey => {id};

  /// The experience it belongs to; deleting the experience deletes it.
  TextColumn get experienceId =>
      text().references(Experiences, #id, onDelete: KeyAction.cascade)();

  /// When the note applies, UTC milliseconds.
  IntColumn get at => integer()();

  /// The note.
  TextColumn get noteText => text().named('text')();

  /// The marker color as 0xAARRGGBB.
  IntColumn get colorArgb =>
      integer().check(colorArgb.isBetweenValues(0, 0xFFFFFFFF))();

  /// Whether the note is drawn on the timeline.
  BoolColumn get showInTimeline =>
      boolean().withDefault(const Constant(true))();

  @override
  List<String> get customConstraints => [
    "CHECK (length(id) = 36 AND substr(id, 15, 1) = '7' "
        "AND substr(id, 20, 1) IN ('8', '9', 'a', 'b'))",
  ];
}

/// A reminder or alert; all are off by default (docs/SPEC.md, "Reminders
/// and alerts").
@DataClassName('ReminderRow')
class Reminders extends Table {
  @override
  String get tableName => 'reminder';

  @override
  bool get isStrict => true;

  /// UUIDv7.
  TextColumn get id => text()();

  @override
  Set<Column<Object>> get primaryKey => {id};

  /// hydration, supplement, redose, frequency or planned.
  TextColumn get kind => text()();

  /// Whether it fires; off until the user turns it on.
  BoolColumn get enabled => boolean().withDefault(const Constant(false))();

  /// When it fires, as JSON.
  TextColumn get schedule => text()();

  /// Kind-specific parameters, as JSON.
  TextColumn get params => text()();

  @override
  List<String> get customConstraints => [
    "CHECK (length(id) = 36 AND substr(id, 15, 1) = '7' "
        "AND substr(id, 20, 1) IN ('8', '9', 'a', 'b'))",
    'CHECK (kind IN '
        "('hydration', 'supplement', 'redose', 'frequency', 'planned'))",
    'CHECK (json_valid(schedule))',
    'CHECK (json_valid(params))',
  ];
}

/// A user preference.
@DataClassName('SettingRow')
class Settings extends Table {
  @override
  String get tableName => 'setting';

  @override
  bool get isStrict => true;

  /// The preference's name.
  TextColumn get key => text()();

  /// Its value, as JSON.
  TextColumn get value => text()();

  @override
  Set<Column<Object>> get primaryKey => {key};

  @override
  List<String> get customConstraints => ['CHECK (json_valid(value))'];
}

/// The active substance dataset; a single row (docs/SPEC.md, "Substance
/// dataset").
@DataClassName('DatasetStateRow')
class DatasetStates extends Table {
  @override
  String get tableName => 'dataset_state';

  @override
  bool get isStrict => true;

  /// Always 1, so the table holds at most one row. It is the rowid, so
  /// writes name it explicitly (an upsert without it would pick rowid 2 and
  /// fail the check).
  IntColumn get id => integer().withDefault(const Constant(1))();

  /// The dataset version, such as "2026.11.20".
  TextColumn get activeVersion => text()();

  /// The dataset schema version, such as "1.0.0".
  TextColumn get schemaVersion => text()();

  /// bundled or downloaded.
  TextColumn get source => text()();

  /// SHA-256 of the dataset file, lowercase hexadecimal.
  TextColumn get sha256 => text()();

  /// When this dataset became active, UTC milliseconds.
  IntColumn get installedAt => integer()();

  /// When updates were last checked, UTC milliseconds; null if never.
  IntColumn get lastCheckAt => integer().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};

  @override
  List<String> get customConstraints => [
    'CHECK (id = 1)',
    "CHECK (source IN ('bundled', 'downloaded'))",
    "CHECK (length(sha256) = 64 AND sha256 NOT GLOB '*[^0-9a-f]*')",
  ];
}
