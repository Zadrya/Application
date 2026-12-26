// SPDX-License-Identifier: GPL-3.0-or-later

/// What an import does to the journal (UC-12), decided before anything is
/// written: the write applies it in one transaction and the preview shows
/// its counts (docs/adr/0041-import-merge-and-replace.md). `planImport`
/// (plan_import.dart) makes it.
library;

import 'package:meta/meta.dart';
import 'package:zadrya/features/backup/domain/export_document.dart';
import 'package:zadrya/features/backup/domain/import_texts.dart';
import 'package:zadrya/features/backup/domain/incoming_journal.dart';
import 'package:zadrya/features/backup/domain/pwj/pwj_mapping.dart';
import 'package:zadrya/features/journal/domain/models/custom_substance.dart';
import 'package:zadrya/features/journal/domain/models/custom_unit.dart';
import 'package:zadrya/features/journal/domain/models/experience.dart';
import 'package:zadrya/features/journal/domain/models/ingestion.dart';
import 'package:zadrya/features/journal/domain/models/shulgin_rating.dart';
import 'package:zadrya/features/journal/domain/models/timed_note.dart';
import 'package:zadrya/features/reminders/domain/reminder.dart';

/// How the file joins the journal.
enum ImportMode {
  /// Adds what the device lacks; nothing on the device is changed or lost.
  merge,

  /// The file takes the place of the journal on the device.
  replace,
}

/// The kinds of record an import holds, one per user table.
enum ImportRecordKind {
  /// `experience`.
  experience,

  /// `ingestion`.
  ingestion,

  /// `shulgin_rating`.
  shulginRating,

  /// `timed_note`.
  timedNote,

  /// `custom_substance`.
  customSubstance,

  /// `custom_unit`.
  customUnit,

  /// `substance_color`.
  substanceColor,

  /// `reminder`.
  reminder,
}

/// Something about a merge the preview has to say, counted per kind.
enum ImportNotice {
  /// The device has the ingestion as planned and the file, with the same id,
  /// as taken, and the user did not confirm it. The device's row is kept, so
  /// the dose does not count until the user marks it as taken.
  plannedHereTakenInFile,

  /// A custom unit with the id of one on the device but another dose per
  /// unit, substance or estimate flag, added under a new id because an
  /// imported dose is counted in it.
  customUnitCopied,

  /// A custom substance with the id of one on the device but other units,
  /// added under a new id because an imported record uses it.
  customSubstanceCopied,

  /// A title or notes only the file has, put where an experience on the device
  /// has none.
  textFilled,

  /// A title or notes of the file that differ from those on the device, added
  /// at the end of the experience's notes.
  textAdded,
}

/// What happens to the records of one kind. Every record of the file is in
/// exactly one of [inserted], [alreadyHere], [keptLocal] and [updated].
@immutable
final class ImportCounts {
  /// Creates the counts.
  const new({
    this.inserted = 0,
    this.alreadyHere = 0,
    this.keptLocal = 0,
    this.updated = 0,
    this.removed = 0,
    this.unreadable = 0,
  });

  /// Records of the file that are added.
  final int inserted;

  /// Records of the file the device already has with the same content.
  final int alreadyHere;

  /// Conflicts: records of the file the device has with other content; the
  /// device's version is kept.
  final int keptLocal;

  /// Records of the file the device has and that change it, without a
  /// conflict: planned doses the user confirmed as taken, experiences whose
  /// text goes into another one, and colors in the place of one that Zadrya
  /// chose.
  final int updated;

  /// Records on the device that a replace deletes.
  final int removed;

  /// Those of [removed] that cannot be read as stored, or whose experience does
  /// not exist, so that no export can hold them (ADR 0040): the preview has to
  /// say that they are lost.
  final int unreadable;

  /// The records of the file.
  int get inFile => inserted + alreadyHere + keptLocal + updated;

  @override
  bool operator ==(Object other) =>
      other is ImportCounts &&
      other.inserted == inserted &&
      other.alreadyHere == alreadyHere &&
      other.keptLocal == keptLocal &&
      other.updated == updated &&
      other.removed == removed &&
      other.unreadable == unreadable;

  @override
  int get hashCode => Object.hash(
    inserted,
    alreadyHere,
    keptLocal,
    updated,
    removed,
    unreadable,
  );

  @override
  String toString() =>
      'ImportCounts(+$inserted, =$alreadyHere, !$keptLocal, ~$updated, '
      '-$removed'
      '${unreadable == 0 ? '' : ', ?$unreadable'})';
}

/// A dose planned on the device that the file has as taken, with the same id
/// or as a similar dose of its own: the preview asks whether it was (ADR 0041,
/// Planned doses, Similar doses). It holds both versions whole, since a
/// confirmed dose becomes the file's.
@immutable
final class PlannedHereTaken {
  /// Creates the question.
  const new({
    required this.here,
    required this.inFile,
    this.unitHere,
    this.unitInFile,
    this.takenHere,
    this.unitTakenHere,
    this.noteAdditions = const [],
  });

  /// The id of the ingestion on the device, to confirm it with.
  String get id => here.id;

  /// The planned dose on the device.
  final Ingestion here;

  /// The dose as the file has it, of the same substance.
  final Ingestion inFile;

  /// The custom unit the dose of [here] is counted in: without it a count
  /// would be read as an amount.
  final CustomUnit? unitHere;

  /// The same for [inFile]; it may not be on the device.
  final CustomUnit? unitInFile;

  /// Whether the file has the dose as the same record. If not, it has a
  /// similar one under another id, which is added when this one is not
  /// confirmed.
  bool get isSameRecord => here.id == inFile.id;

  /// Another dose on the device, already taken, that is equal or similar to
  /// [inFile] and no other dose of the file: the user may have logged this one
  /// by hand, and it would then count twice. Several questions can name the
  /// same one.
  ///
  /// Null does not mean that the dose was not logged yet, and the question must
  /// not say so: one logged by hand an hour later, or one that is another dose
  /// of the file, planned ones included, is not named (ADR 0041, Planned
  /// doses).
  final Ingestion? takenHere;

  /// The custom unit [takenHere] is counted in.
  final CustomUnit? unitTakenHere;

  /// What confirming it also adds to the notes, unless they hold it: the
  /// [ImportPlan.noteAdditions] it would have.
  final List<PwjNoteAddition> noteAdditions;

  @override
  bool operator ==(Object other) =>
      other is PlannedHereTaken &&
      other.here == here &&
      other.inFile == inFile &&
      other.unitHere == unitHere &&
      other.unitInFile == unitInFile &&
      other.takenHere == takenHere &&
      other.unitTakenHere == unitTakenHere &&
      _sameAdditions(other.noteAdditions, noteAdditions);

  @override
  int get hashCode => Object.hash(
    here,
    inFile,
    unitHere,
    unitInFile,
    takenHere,
    unitTakenHere,
    Object.hashAll(noteAdditions),
  );

  static bool _sameAdditions(List<PwjNoteAddition> a, List<PwjNoteAddition> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

/// Whether the user is asked the same with [now] as with [before], so that the
/// answers still hold: the same doses, with everything the questions show
/// (docs/adr/0050-import-flow.md, The questions about planned doses).
bool asksTheSame(List<PlannedHereTaken> before, List<PlannedHereTaken> now) {
  if (before.length != now.length) return false;
  for (var i = 0; i < now.length; i++) {
    if (before[i] != now[i]) return false;
  }
  return true;
}

/// A dose was confirmed as taken that is not one of
/// [ImportPlan.plannedHereTakenInFile]: the journal or the file is not the
/// one the user was asked about.
final class NotPlannedHereException implements Exception {
  /// Creates the exception.
  const new();

  @override
  String toString() => 'NotPlannedHereException()';
}

/// Text of the file added to the notes of an experience on the device.
@immutable
sealed class AddedText {
  const new();
}

/// The title of an experience of the file, on one line. It is written after a
/// label in the user's language, and found again without it (`holdsTitle`).
final class AddedTitle extends AddedText {
  /// Creates the addition.
  const new(this.title);

  /// The title.
  final String title;
}

/// The notes of an experience of the file.
final class AddedNotes extends AddedText {
  /// Creates the addition.
  const new(this.notes);

  /// The notes.
  final String notes;
}

/// The title and notes of an experience on the device once the experiences of
/// the file that merge into it brought theirs.
@immutable
final class ExperienceText {
  /// Creates the text, keeping an unmodifiable copy of [added].
  new({
    required this.title,
    required this.notes,
    Iterable<AddedText> added = const [],
  }) : added = List.unmodifiable(added);

  /// The title: the device's, or the file's when it had none.
  final String title;

  /// The notes before [added]: the device's, or the file's when it had none.
  final String notes;

  /// What comes after them, in order.
  final List<AddedText> added;

  /// The whole notes, a title after [titleLabel] ("Title: Concert").
  String notesWith({required String titleLabel}) => addToNotes(notes, [
    for (final text in added)
      switch (text) {
        AddedTitle(:final title) => '$titleLabel: $title',
        AddedNotes(:final notes) => notes,
      },
  ]);
}

/// The plan of one import. The write deletes the tables of [deletes] and the
/// rows of [reminderDeletes], then inserts the lists, in the order of the
/// fields (a record comes after those it refers to), then changes the rows of
/// [ingestionUpdates], [experienceTexts] and [sortAtUpdates].
@immutable
final class ImportPlan {
  /// Creates the plan, keeping unmodifiable copies of the collections.
  new({
    required this.mode,
    required Map<ImportRecordKind, ImportCounts> counts,
    Iterable<CustomSubstance> customSubstances = const [],
    Iterable<CustomUnit> customUnits = const [],
    Iterable<Experience> experiences = const [],
    Iterable<Ingestion> ingestions = const [],
    Iterable<ShulginRating> ratings = const [],
    Iterable<TimedNote> timedNotes = const [],
    Iterable<ExportedSubstanceColor> substanceColors = const [],
    Iterable<Reminder> reminders = const [],
    Set<ImportRecordKind> deletes = const {},
    Set<String> reminderDeletes = const {},
    Iterable<Ingestion> ingestionUpdates = const [],
    Map<String, ExperienceText> experienceTexts = const {},
    Map<String, DateTime> sortAtUpdates = const {},
    Map<String, List<PwjNoteAddition>> noteAdditions = const {},
    Map<String, String> experienceIds = const {},
    Map<String, String> customSubstanceIds = const {},
    Map<String, String> customUnitIds = const {},
    Map<ImportNotice, int> notices = const {},
    Iterable<PlannedHereTaken> plannedHereTakenInFile = const [],
    Map<PwjIssueKind, int> fileIssues = const {},
    this.settings,
    this.firstAt,
    this.lastAt,
    this.canExportFirst = true,
    this.leavesSettings = false,
    this.fileHidesNames = false,
  }) : counts = Map.unmodifiable({
         for (final kind in ImportRecordKind.values)
           kind: counts[kind] ?? const ImportCounts(),
       }),
       customSubstances = List.unmodifiable(customSubstances),
       customUnits = List.unmodifiable(customUnits),
       experiences = List.unmodifiable(experiences),
       ingestions = List.unmodifiable(ingestions),
       ratings = List.unmodifiable(ratings),
       timedNotes = List.unmodifiable(timedNotes),
       substanceColors = List.unmodifiable(substanceColors),
       reminders = List.unmodifiable(reminders),
       deletes = Set.unmodifiable(deletes),
       reminderDeletes = Set.unmodifiable(reminderDeletes),
       ingestionUpdates = List.unmodifiable(ingestionUpdates),
       experienceTexts = Map.unmodifiable(experienceTexts),
       sortAtUpdates = Map.unmodifiable(sortAtUpdates),
       noteAdditions = Map.unmodifiable(noteAdditions),
       experienceIds = Map.unmodifiable(experienceIds),
       customSubstanceIds = Map.unmodifiable(customSubstanceIds),
       customUnitIds = Map.unmodifiable(customUnitIds),
       notices = Map.unmodifiable(notices),
       plannedHereTakenInFile = List.unmodifiable(plannedHereTakenInFile),
       fileIssues = Map.unmodifiable(fileIssues);

  /// Merge or replace.
  final ImportMode mode;

  /// The kinds whose rows on the device are deleted first; empty for a
  /// merge. A kind the file's format does not have is not in it.
  final Set<ImportRecordKind> deletes;

  /// The ids of the frequency alerts to delete although the other reminders
  /// stay: their custom substance goes with a replace whose file has no
  /// reminders. Empty when [deletes] has the reminders.
  final Set<String> reminderDeletes;

  /// The custom substances to insert.
  final List<CustomSubstance> customSubstances;

  /// The custom units to insert.
  final List<CustomUnit> customUnits;

  /// The experiences to insert, with their sort time.
  final List<Experience> experiences;

  /// The ingestions to insert, in inserted experiences or in ones already on
  /// the device.
  final List<Ingestion> ingestions;

  /// The ratings to insert.
  final List<ShulginRating> ratings;

  /// The timed notes to insert.
  final List<TimedNote> timedNotes;

  /// The substance colors to insert, or to write over one that Zadrya chose.
  final List<ExportedSubstanceColor> substanceColors;

  /// The reminders to insert, every one disabled.
  final List<Reminder> reminders;

  /// The ingestions on the device that change, whole, with the id and the
  /// experience they have there: the planned doses confirmed as taken.
  final List<Ingestion> ingestionUpdates;

  /// The new title and notes of the experiences on the device that get text of
  /// the file, by id.
  final Map<String, ExperienceText> experienceTexts;

  /// The new `sort_at` of the experiences on the device that gain an
  /// ingestion, or have one of [ingestionUpdates], by id, when it changes.
  final Map<String, DateTime> sortAtUpdates;

  /// What to append to the notes of an inserted experience, or of an inserted
  /// or updated ingestion, by its id, unless they already hold it.
  final Map<String, List<PwjNoteAddition>> noteAdditions;

  /// The stored preferences that take the place of the device's; null leaves
  /// the device's as they are. [datasetUpdatesSetting] is never among them: the
  /// device's stays, whatever the file says. Substance names hidden on the
  /// device stay hidden unless [hideNamesSetting] here is false
  /// (`hidesNamesAfterReplace`).
  final Map<String, Object?>? settings;

  /// The experience on the device each merged experience of the file goes
  /// into, by its id in the file, when the two ids differ.
  final Map<String, String> experienceIds;

  /// The id each custom substance of the file has on the device after the
  /// import, by its id in the file, when the two differ.
  final Map<String, String> customSubstanceIds;

  /// The same for the custom units.
  final Map<String, String> customUnitIds;

  /// What happens to the records of each kind; every kind has an entry.
  final Map<ImportRecordKind, ImportCounts> counts;

  /// The notices of a merge, by kind; a kind without any has no entry.
  final Map<ImportNotice, int> notices;

  /// The doses to ask about, in file order, whether or not they were
  /// confirmed for this plan. One with the same id whose substance differs is
  /// not here, only in [ImportNotice.plannedHereTakenInFile]: its dose is of
  /// something else.
  final List<PlannedHereTaken> plannedHereTakenInFile;

  /// Whether the file has settings that are not imported: a merge keeps the
  /// device's.
  final bool leavesSettings;

  /// Whether the file has substance names hidden and the plan is a merge. The
  /// import of the first launch then hides them here too (ADR 0051); any other
  /// merge keeps the device's choice.
  final bool fileHidesNames;

  /// Whether an export can save the journal on the device before this import.
  /// It cannot when a row of it cannot be read or its records do not fit
  /// together, whatever the plan deletes (ADR 0040).
  final bool canExportFirst;

  /// What reading the file changed, by kind, whether or not the record is
  /// inserted; a kind without any has no entry.
  final Map<PwjIssueKind, int> fileIssues;

  /// The earliest moment in the file: the start of an ingestion, or the sort
  /// time of an experience without any. Null when it has no experience.
  final DateTime? firstAt;

  /// The latest such moment; in the future when the file has planned doses.
  final DateTime? lastAt;
}
