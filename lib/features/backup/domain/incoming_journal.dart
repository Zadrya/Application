// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:meta/meta.dart';
import 'package:zadrya/features/backup/domain/export_document.dart';
import 'package:zadrya/features/backup/domain/import_format.dart';
import 'package:zadrya/features/backup/domain/pwj/pwj_mapping.dart';
import 'package:zadrya/features/journal/domain/experience_grouping.dart';
import 'package:zadrya/features/journal/domain/models/custom_substance.dart';
import 'package:zadrya/features/journal/domain/models/custom_unit.dart';
import 'package:zadrya/features/journal/domain/models/experience.dart';
import 'package:zadrya/features/reminders/domain/reminder.dart';

/// The name, in the file and in the database, of the setting that hides
/// substance names outside the app.
const hideNamesSetting = 'privacy.hideSubstanceNames';

/// The name, in the file and in the database, of the setting that lets the app
/// check for new substance data by itself. It belongs to the device: no import
/// changes it (ADR 0041, Replace).
const datasetUpdatesSetting = 'dataset.updates.enabled';

/// A validated file, whatever its format: the one input of the import plan,
/// its preview and its write (UC-12;
/// docs/adr/0048-import-detection-and-reading.md).
///
/// What a format does not have is null, never an empty value: a replace must
/// not read "this file has no settings" as "reset the settings" (ADR 0042,
/// Result).
@immutable
final class IncomingJournal {
  /// The journal of a Zadrya [document], read from a file of [format]. Every
  /// `sortAt` is computed again from the ingestions (ADR 0018, ADR 0040), so
  /// an edited file cannot misplace an experience; one without ingestions
  /// keeps its own.
  new fromDocument(ExportDocument document, {required this.format})
    : experiences = List.unmodifiable(document.experiences.map(_sorted)),
      customSubstances = document.customSubstances,
      customUnits = document.customUnits,
      substanceColors = document.substanceColors,
      reminders = document.reminders,
      settings = document.settings,
      exportedAt = document.exportedAt,
      appVersion = document.appVersion,
      datasetVersion = document.datasetVersion,
      noteAdditions = const {},
      issues = const [];

  /// The journal of a mapped PsychonautWiki Journal export.
  new fromPwj(PwjMappedJournal journal)
    : format = ImportFormat.pwjJson,
      experiences = List.unmodifiable(journal.experiences),
      customSubstances = List.unmodifiable(journal.customSubstances),
      customUnits = List.unmodifiable(journal.customUnits),
      substanceColors = List.unmodifiable(journal.substanceColors),
      reminders = null,
      settings = null,
      exportedAt = null,
      appVersion = null,
      datasetVersion = null,
      noteAdditions = Map.unmodifiable({
        for (final MapEntry(:key, :value) in journal.noteAdditions.entries)
          key: List<PwjNoteAddition>.unmodifiable(value),
      }),
      issues = List.unmodifiable(journal.issues);

  /// The format of the file.
  final ImportFormat format;

  /// The experiences, each with its ingestions, ratings and timed notes.
  final List<ExportedExperience> experiences;

  /// The custom substances.
  final List<CustomSubstance> customSubstances;

  /// The custom units.
  final List<CustomUnit> customUnits;

  /// The substance colors, one per substance reference.
  final List<ExportedSubstanceColor> substanceColors;

  /// The reminders; null for PsychonautWiki Journal.
  final List<Reminder>? reminders;

  /// The stored preferences, by `SettingKey.name`; null for PsychonautWiki
  /// Journal.
  final Map<String, Object?>? settings;

  /// When the file was exported; null for PsychonautWiki Journal.
  final DateTime? exportedAt;

  /// The version of the app that made it; null for PsychonautWiki Journal.
  final String? appVersion;

  /// The dataset version it was made with; null for PsychonautWiki Journal.
  final String? datasetVersion;

  /// What the writer appends to the notes of a record, by experience or
  /// ingestion id; empty for a Zadrya file.
  final Map<String, List<PwjNoteAddition>> noteAdditions;

  /// What the mapping changed, for the preview; empty for a Zadrya file.
  final List<PwjIssue> issues;

  static ExportedExperience _sorted(ExportedExperience record) {
    final experience = record.experience;
    final sortAt = experienceSortAt(record.ingestions);
    if (sortAt == null || sortAt == experience.sortAt) return record;
    return ExportedExperience(
      Experience(
        id: experience.id,
        createdAt: experience.createdAt,
        sortAt: sortAt,
        title: experience.title,
        locationText: experience.locationText,
        notes: experience.notes,
        isFavorite: experience.isFavorite,
      ),
      ingestions: record.ingestions,
      ratings: record.ratings,
      timedNotes: record.timedNotes,
    );
  }
}
