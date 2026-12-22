// SPDX-License-Identifier: GPL-3.0-or-later

/// The words of the import (UC-12): what each count, notice, refusal and
/// failure says, and what an import writes into notes.
library;

import 'package:intl/intl.dart';
import 'package:zadrya/features/backup/application/import_flow.dart';
import 'package:zadrya/features/backup/domain/import_format.dart';
import 'package:zadrya/features/backup/domain/import_plan.dart';
import 'package:zadrya/features/backup/domain/pwj/pwj_mapping.dart';
import 'package:zadrya/features/journal/presentation/experience_dialogs.dart'
    show ratingLabel;
import 'package:zadrya/features/journal/presentation/log_labels.dart'
    show formatDose;
import 'package:zadrya/l10n/generated/app_localizations.dart';

/// The words an import writes into notes, in the language of [l10n].
ImportWording importWording(AppLocalizations l10n) => ImportWording(
  titleLabel: l10n.importNoteTitle,
  addition: (addition) {
    String amount(double value, String units) {
      final number = formatDose(l10n, value);
      return units.trim().isEmpty
          ? number
          : l10n.experienceDose(number, units.trim());
    }

    return switch (addition) {
      PwjCoordinates(:final latitude?, :final longitude?) =>
        l10n.importNoteCoordinates(
          formatDose(l10n, latitude),
          formatDose(l10n, longitude),
        ),
      PwjCoordinates(:final latitude?) => l10n.importNoteLatitude(
        formatDose(l10n, latitude),
      ),
      // The mapping adds none without a latitude and a longitude.
      PwjCoordinates(:final longitude) => l10n.importNoteLongitude(
        formatDose(l10n, longitude ?? 0),
      ),
      PwjOverallRating(:final option) => l10n.importNoteRating(
        ratingLabel(l10n, option),
      ),
      PwjOriginalDose(:final dose, :final units) => l10n.importNoteDose(
        amount(dose, units),
      ),
      PwjOriginalDeviation(:final deviation, :final units) =>
        l10n.importNoteDeviation(amount(deviation, units)),
    };
  },
);

/// The name of a kind of record.
String importKindLabel(AppLocalizations l10n, ImportRecordKind kind) =>
    switch (kind) {
      ImportRecordKind.experience => l10n.importKindExperiences,
      ImportRecordKind.ingestion => l10n.experienceIngestionsTitle,
      ImportRecordKind.shulginRating => l10n.experienceRatingsTitle,
      ImportRecordKind.timedNote => l10n.experienceTimedNotesTitle,
      ImportRecordKind.customSubstance => l10n.importKindSubstances,
      ImportRecordKind.customUnit => l10n.settingsCustomUnitsTitle,
      ImportRecordKind.substanceColor => l10n.importKindColors,
      ImportRecordKind.reminder => l10n.importKindReminders,
    };

/// [count] records of [kind], as a phrase of its own.
String importRows(AppLocalizations l10n, ImportRecordKind kind, int count) =>
    switch (kind) {
      ImportRecordKind.experience => l10n.exportRowsExperiences(count),
      ImportRecordKind.ingestion => l10n.exportRowsIngestions(count),
      ImportRecordKind.shulginRating => l10n.exportRowsRatings(count),
      ImportRecordKind.timedNote => l10n.exportRowsNotes(count),
      ImportRecordKind.customSubstance => l10n.exportRowsSubstances(count),
      ImportRecordKind.customUnit => l10n.exportRowsUnits(count),
      ImportRecordKind.substanceColor => l10n.exportRowsColors(count),
      ImportRecordKind.reminder => l10n.exportRowsReminders(count),
    };

/// What happens to the records of one kind, or what happened once [done]: a
/// line for each count that is not zero.
List<String> importCountLines(
  AppLocalizations l10n,
  ImportCounts counts, {
  required bool done,
}) => [
  if (counts.removed > 0) l10n.importCountDeleted(counts.removed),
  if (counts.unreadable > 0) l10n.importCountUnreadable(counts.unreadable),
  if (counts.inserted > 0)
    if (done)
      l10n.importCountAdded(counts.inserted)
    else
      l10n.importCountNew(counts.inserted),
  if (counts.updated > 0) l10n.importCountUpdated(counts.updated),
  if (counts.alreadyHere > 0) l10n.importCountHere(counts.alreadyHere),
  if (counts.keptLocal > 0) l10n.importCountConflict(counts.keptLocal),
];

/// One notice of a merge with its count.
String importNoticeText(
  AppLocalizations l10n,
  ImportNotice notice,
  int count,
) => switch (notice) {
  ImportNotice.plannedHereTakenInFile => l10n.importNoticePlanned(count),
  ImportNotice.customUnitCopied => l10n.importNoticeUnitCopied(count),
  ImportNotice.customSubstanceCopied => l10n.importNoticeSubstanceCopied(count),
  ImportNotice.textFilled => l10n.importNoticeFilled(count),
  ImportNotice.textAdded => l10n.importNoticeAdded(count),
};

/// One kind of issue of the file with its count. The two about zones are of
/// the whole file, so they have none.
String importIssueText(
  AppLocalizations l10n,
  PwjIssueKind kind,
  int count,
) => switch (kind) {
  PwjIssueKind.zoneAssumed => l10n.importIssueZoneAssumed,
  PwjIssueKind.zoneUnknown => l10n.importIssueZoneUnknown,
  PwjIssueKind.zeroDose => l10n.importIssueZeroDose(count),
  PwjIssueKind.negativeDose => l10n.importIssueNegativeDose(count),
  PwjIssueKind.deviationDropped => l10n.importIssueDeviationDropped(count),
  PwjIssueKind.deviationMadeEstimate => l10n.importIssueDeviationEstimate(
    count,
  ),
  PwjIssueKind.endBeforeStart => l10n.importIssueEndBeforeStart(count),
  PwjIssueKind.futureIngestion => l10n.importIssueFuture(count),
  PwjIssueKind.staleCustomUnit => l10n.importIssueStaleUnit(count),
  PwjIssueKind.customUnitOfAnotherSubstance => l10n.importIssueForeignUnit(
    count,
  ),
  PwjIssueKind.customUnitDoseUnknown => l10n.importIssueUnitDoseUnknown(count),
  PwjIssueKind.customUnitNotInBaseUnit => l10n.importIssueUnitNotBase(count),
  PwjIssueKind.customUnitDeviationDropped => l10n.importIssueUnitDeviation(
    count,
  ),
  PwjIssueKind.customUnitRepeated => l10n.importIssueUnitRepeated(count),
  PwjIssueKind.customUnitNoteDropped => l10n.importIssueUnitNote(count),
  PwjIssueKind.customSubstanceRepeated => l10n.importIssueSubstanceRepeated(
    count,
  ),
  PwjIssueKind.customSubstanceShadowed => l10n.importIssueSubstanceShadowed(
    count,
  ),
  PwjIssueKind.substanceNotInCatalog => l10n.importIssueNotInCatalog(count),
  PwjIssueKind.substanceColorSkipped => l10n.importIssueColorSkipped(count),
  PwjIssueKind.emptyExperience => l10n.importIssueEmptyExperience(count),
  PwjIssueKind.overallRating => l10n.importIssueOverallRating(count),
};

/// The title and the text of a refused file. Running out of memory is not the
/// file's fault, nor is a wrong password, so their titles do not blame it
/// either (ADR 0050).
(String, String) importRefusalTexts(
  AppLocalizations l10n,
  ImportRefusalKind kind,
) => (
  switch (kind) {
    ImportRefusalKind.outOfMemory => l10n.importStoppedTitle,
    ImportRefusalKind.wrongPassword => l10n.importNotOpenedTitle,
    _ => l10n.importRefusedTitle,
  },
  switch (kind) {
    ImportRefusalKind.tooLarge => l10n.importRefusedTooLarge,
    ImportRefusalKind.unreadable => l10n.importRefusedUnreadable,
    ImportRefusalKind.outOfMemory => l10n.importRefusedOutOfMemory,
    ImportRefusalKind.unknownFormat => l10n.importRefusedUnknownFormat,
    ImportRefusalKind.newerZadrya => l10n.importRefusedNewer,
    ImportRefusalKind.damaged => l10n.importRefusedDamaged,
    ImportRefusalKind.wrongPassword => l10n.importRefusedPassword,
  },
);

/// What failed on the device.
String importProblemText(AppLocalizations l10n, ImportFlowProblem problem) =>
    switch (problem) {
      ImportFlowProblem.picking => l10n.importFailedPicking,
      ImportFlowProblem.pickerBusy => l10n.importFailedPickerBusy,
      ImportFlowProblem.reading => l10n.importFailedReading,
      ImportFlowProblem.planning => l10n.importFailedPlanning,
      ImportFlowProblem.writing => l10n.importFailedWriting,
    };

/// Why the last password did not open the file.
String importPasswordProblemText(
  AppLocalizations l10n,
  ImportPasswordProblem problem,
) => switch (problem) {
  ImportPasswordProblem.notOpened => l10n.importPasswordNotOpened,
  ImportPasswordProblem.outOfMemory => l10n.importPasswordOutOfMemory,
  ImportPasswordProblem.failed => l10n.importPasswordFailed,
};

/// The dates of a file, on this device's clock; null for one without any.
String? importDatesText(
  AppLocalizations l10n,
  String locale,
  DateTime? first,
  DateTime? last,
) {
  if (first == null || last == null) return null;
  final format = DateFormat.yMMMd(locale);
  final (from, to) = (
    format.format(first.toLocal()),
    format.format(last.toLocal()),
  );
  return from == to ? l10n.importDatesOneDay(from) : l10n.importDates(from, to);
}
