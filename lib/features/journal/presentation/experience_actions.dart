// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:zadrya/core/time/time_providers.dart';
import 'package:zadrya/features/dataset/application/active_dataset.dart';
import 'package:zadrya/features/journal/application/journal_providers.dart';
import 'package:zadrya/features/journal/domain/models/experience.dart';
import 'package:zadrya/features/journal/domain/models/ingestion.dart';
import 'package:zadrya/features/journal/domain/models/shulgin_rating.dart';
import 'package:zadrya/features/journal/domain/models/timed_note.dart';
import 'package:zadrya/features/journal/domain/redose_plan.dart';
import 'package:zadrya/features/journal/presentation/calendar_labels.dart';
import 'package:zadrya/features/journal/presentation/delete_experience.dart';
import 'package:zadrya/features/journal/presentation/experience_dialogs.dart';
import 'package:zadrya/features/journal/presentation/interaction_warning_screen.dart';
import 'package:zadrya/features/journal/presentation/log_ingestion_screen.dart';
import 'package:zadrya/features/journal/presentation/redose_sheet.dart';
import 'package:zadrya/features/substances/domain/interactions/interaction_index.dart';
import 'package:zadrya/features/substances/domain/interactions/logging_check.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

/// The edits of the experience screen. Each one writes, then offers a 5 s
/// undo; a write that fails says so and changes nothing
/// (docs/adr/0034-experience-screen.md, Undo).
mixin ExperienceActions<W extends ConsumerStatefulWidget> on ConsumerState<W> {
  /// The experience shown.
  Experience get experience;

  /// The zone of its clock times.
  tz.Location get zone;

  /// Leaves the screen.
  VoidCallback get onLeave;

  ExperienceRepository get _experiences =>
      ref.read(experienceRepositoryProvider);

  /// Now, in whole UTC milliseconds.
  DateTime get _now => DateTime.fromMillisecondsSinceEpoch(
    ref.read(clockProvider).now().millisecondsSinceEpoch,
    isUtc: true,
  );

  /// Runs [write]; on success shows [done] with an undo that runs [undo],
  /// on failure shows [failed]. Returns whether it was written.
  Future<bool> _write<T>(
    Future<T> Function() write, {
    required String Function(AppLocalizations) done,
    required Future<void> Function(T written) undo,
    String Function(AppLocalizations)? failed,
  }) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final T written;
    try {
      written = await write();
    } on Object catch (_) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text((failed ?? (l) => l.experienceSaveFailed)(l10n)),
            persist: false,
          ),
        );
      return false;
    }
    showUndo(messenger, l10n, done(l10n), () => undo(written));
    return true;
  }

  /// Shows [message] for [duration] with an undo that runs [undo], and then
  /// says whether the undo worked.
  static void showUndo(
    ScaffoldMessengerState messenger,
    AppLocalizations l10n,
    String message,
    Future<void> Function() undo, {
    Duration duration = undoDuration,
  }) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          duration: duration,
          persist: false,
          action: SnackBarAction(
            label: l10n.experienceUndo,
            onPressed: () async {
              String outcome;
              try {
                await undo();
                outcome = l10n.experienceUndone;
              } on Object catch (_) {
                outcome = l10n.experienceUndoFailed;
              }
              messenger.showSnackBar(
                SnackBar(content: Text(outcome), persist: false),
              );
            },
          ),
        ),
      );
  }

  /// Deletes the whole experience, without a question, and leaves the screen
  /// (`deleteExperience`).
  Future<void> deleteWholeExperience() async {
    // This part of the screen can be gone before the write returns.
    final leave = onLeave;
    final deleted = await deleteExperience(
      ScaffoldMessenger.of(context),
      AppLocalizations.of(context),
      ref.read(journalUndoProvider),
      experience.id,
    );
    if (deleted) leave();
  }

  /// Turns the favorite on or off.
  Future<void> toggleFavorite() {
    final id = experience.id;
    final was = experience.isFavorite;
    return _write(
      () => _experiences.updateDetails(id, isFavorite: !was),
      done: (l) => l.experienceSaved,
      undo: (_) => _experiences.updateDetails(id, isFavorite: was),
    );
  }

  /// Edits the title, location and notes.
  Future<void> editDetails() async {
    final id = experience.id;
    final before = (
      title: experience.title,
      location: experience.locationText,
      notes: experience.notes,
    );
    final after = await showDetailsDialog(context, before);
    if (after == null || after == before || !mounted) return;
    await _write(
      () => _experiences.updateDetails(
        id,
        title: after.title,
        locationText: after.location,
        notes: after.notes,
      ),
      done: (l) => l.experienceSaved,
      undo: (_) => _experiences.updateDetails(
        id,
        title: before.title,
        locationText: before.location,
        notes: before.notes,
      ),
    );
  }

  /// Adds a rating.
  Future<void> addRating() async {
    final input = await showRatingDialog(context, at: _now, zone: zone);
    if (input == null || !mounted) return;
    await _write(
      () => _experiences.addRating(
        experience.id,
        at: input.at,
        option: input.option,
      ),
      done: (l) => l.experienceSaved,
      undo: (rating) => _experiences.deleteRating(rating.id),
    );
  }

  /// Edits [rating].
  Future<void> editRating(ShulginRating rating) async {
    final input = await showRatingDialog(
      context,
      at: rating.at,
      zone: zone,
      option: rating.option,
    );
    if (input == null || !mounted) return;
    final edited = ShulginRating(
      id: rating.id,
      experienceId: rating.experienceId,
      at: input.at,
      option: input.option,
    );
    if (edited == rating) return;
    await _write(
      () => _experiences.updateRating(edited),
      done: (l) => l.experienceSaved,
      undo: (_) => _experiences.updateRating(rating),
    );
  }

  /// Deletes [rating].
  Future<void> deleteRating(ShulginRating rating) {
    final undo = ref.read(journalUndoProvider);
    return _write(
      () => undo.deleteRating(rating.id),
      done: (l) => l.experienceDeleted,
      undo: undo.restore,
      failed: (l) => l.experienceDeleteFailed,
    );
  }

  /// Adds a timed note.
  Future<void> addNote() async {
    final input = await showNoteDialog(
      context,
      initial: (at: _now, text: '', showInTimeline: true),
      zone: zone,
      editing: false,
    );
    if (input == null || !mounted) return;
    await _write(
      () => _experiences.addTimedNote(
        experience.id,
        at: input.at,
        text: input.text,
        // Stored only because the format keeps a color; never drawn.
        colorArgb: newNoteColorArgb,
        showInTimeline: input.showInTimeline,
      ),
      done: (l) => l.experienceSaved,
      undo: (note) => _experiences.deleteTimedNote(note.id),
    );
  }

  /// Edits [note].
  Future<void> editNote(TimedNote note) async {
    final input = await showNoteDialog(
      context,
      initial: (
        at: note.at,
        text: note.text,
        showInTimeline: note.showInTimeline,
      ),
      zone: zone,
      editing: true,
    );
    if (input == null || !mounted) return;
    final edited = TimedNote(
      id: note.id,
      experienceId: note.experienceId,
      at: input.at,
      text: input.text,
      // The stored color is kept as is.
      colorArgb: note.colorArgb,
      showInTimeline: input.showInTimeline,
    );
    if (edited == note) return;
    await _write(
      () => _experiences.updateTimedNote(edited),
      done: (l) => l.experienceSaved,
      undo: (_) => _experiences.updateTimedNote(note),
    );
  }

  /// Deletes [note].
  Future<void> deleteNote(TimedNote note) {
    final undo = ref.read(journalUndoProvider);
    return _write(
      () => undo.deleteTimedNote(note.id),
      done: (l) => l.experienceDeleted,
      undo: undo.restore,
      failed: (l) => l.experienceDeleteFailed,
    );
  }

  /// Edits [ingestion] in the logging form; the undo writes it back.
  /// With [markingTaken], the planned [ingestion] (a time range) is turned
  /// into a real one at the times the user gives (docs/adr/0036-plan-redose.md).
  Future<void> editIngestion(
    Ingestion ingestion, {
    bool markingTaken = false,
  }) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final change = await Navigator.of(context).push<IngestionChange>(
      MaterialPageRoute(
        builder: (_) =>
            LogIngestionScreen(editing: ingestion, markingTaken: markingTaken),
      ),
    );
    if (change is! IngestionChangeApplied) return;
    final repository = ref.read(ingestionRepositoryProvider);
    final done = markingTaken
        ? l10n.redoseMarkedTakenRange
        : l10n.experienceSaved;
    showUndo(messenger, l10n, done, () async {
      final undone = await repository.edit(ingestion);
      if (undone is! IngestionChangeApplied) {
        throw StateError('the undo would move the ingestion');
      }
    });
  }

  /// Plans a redose of one of [ingestions]' substances and consumers (UC-04,
  /// docs/adr/0036-plan-redose.md): asks which when there are several, then
  /// opens the logging form in its plan mode, which saves and offers the
  /// undo.
  Future<void> planRedose(
    List<Ingestion> ingestions,
    String Function(String ref) nameOf, [
    List<String> companions = const [],
  ]) async {
    final choices = redoseChoices(ingestions);
    if (choices.isEmpty) return;
    final template = choices.length == 1
        ? choices.single
        : await showRedoseChoiceSheet(
            context,
            choices: choices,
            nameOf: nameOf,
            companions: companions,
          );
    if (template == null || !mounted) return;
    await Navigator.of(context).push<LoggedIngestion>(
      MaterialPageRoute(builder: (_) => LogIngestionScreen(redoseOf: template)),
    );
  }

  /// Marks the planned [ingestion] as taken now (`markTaken`, UC-04,
  /// docs/adr/0036-plan-redose.md). The interaction check runs again at the
  /// new time, and its warning comes first; when the catalog or the journal
  /// cannot be read, nothing changes and the snackbar says so. The undo
  /// writes the planned ingestion back.
  Future<void> markIngestionTaken(Ingestion ingestion) async {
    // A time range is not marked in one tap: the form asks when it really
    // started and ended.
    if (ingestion.endAt != null) {
      await editIngestion(ingestion, markingTaken: true);
      return;
    }
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final dataset = ref.read(activeDatasetProvider);
    final journal = ref.read(allIngestionsProvider);
    final custom = ref.read(customSubstancesProvider);
    // A value read before an error is stale: none is used. The custom
    // substances name what the check resolves, so they are needed too.
    final catalog = dataset.hasError ? null : dataset.value;
    final stored = journal.hasError ? null : journal.value;
    final customs = custom.hasError ? null : custom.value;
    if (catalog == null || stored == null || customs == null) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(l10n.redoseMarkTakenUnavailable),
            persist: false,
          ),
        );
      return;
    }
    final names = {for (final s in customs.items) s.id: s.name};
    final taken = markTaken(ingestion, _now);
    final check = LoggingCheck.run(
      index: InteractionIndex(catalog, customNames: names),
      substanceRef: taken.substanceRef,
      at: taken.startAt,
      ingestions: [
        for (final other in stored.items)
          if (other.id != ingestion.id) other,
      ],
      consumerName: taken.consumerName,
    );
    if (check.entries.isNotEmpty) {
      final proceed = await showInteractionWarning(
        context,
        check: check,
        nameOf: (ref) => substanceName(l10n, names, ref),
      );
      if (!proceed || !mounted) return;
    }
    final time = formatInZone(context, taken.endAt ?? taken.startAt, zone);
    final repository = ref.read(ingestionRepositoryProvider);
    await _write(
      () => repository.edit(taken),
      done: (l) => l.redoseMarkedTaken(time),
      undo: (_) async {
        final undone = await repository.edit(ingestion);
        if (undone is! IngestionChangeApplied) {
          throw StateError('the undo would move the ingestion');
        }
      },
    );
  }

  /// Deletes [ingestion]; the last one asks first, then deletes the
  /// experience with it and leaves the screen. The undo puts back every row
  /// the delete took.
  Future<void> deleteIngestion(Ingestion ingestion) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final undo = ref.read(journalUndoProvider);
    // The screen decides whether it is still there: this part of it can be
    // gone before the write returns.
    final leave = onLeave;
    void failed() => messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(l10n.experienceDeleteFailed), persist: false),
      );
    try {
      var result = await undo.deleteIngestion(ingestion.id);
      if (result.change is NeedsEmptiedExperienceConfirmation) {
        if (!mounted || !await _confirmLast()) return;
        result = await undo.deleteIngestion(
          ingestion.id,
          deleteEmptiedExperience: true,
        );
      }
      final deleted = result.deleted;
      if (deleted == null) {
        failed();
        return;
      }
      final whole =
          (result.change as IngestionChangeApplied).deletedExperienceId != null;
      showUndo(
        messenger,
        l10n,
        whole ? l10n.experienceDeletedWhole : l10n.experienceDeleted,
        () => undo.restore(deleted),
      );
      if (whole) leave();
    } on Object catch (_) {
      failed();
    }
  }

  Future<bool> _confirmLast() async {
    final l10n = AppLocalizations.of(context);
    final material = MaterialLocalizations.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.experienceDeleteLastTitle),
        content: Text(l10n.experienceDeleteLastBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(material.cancelButtonLabel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.experienceDeleteLastConfirm),
          ),
        ],
      ),
    );
    return confirmed ?? false;
  }
}
