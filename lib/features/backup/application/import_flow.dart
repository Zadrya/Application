// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:zadrya/core/platform/lost_pick_data.dart';
import 'package:zadrya/core/time/time_providers.dart';
import 'package:zadrya/core/time/time_zones.dart';
import 'package:zadrya/core/work/work_in_flight.dart';
import 'package:zadrya/features/backup/application/export_service.dart';
import 'package:zadrya/features/backup/data/export_schema_asset.dart';
import 'package:zadrya/features/backup/data/import_file_picker.dart';
import 'package:zadrya/features/backup/data/import_reader.dart';
import 'package:zadrya/features/backup/data/import_writer.dart';
import 'package:zadrya/features/backup/domain/import_flow_state.dart';
import 'package:zadrya/features/backup/domain/import_format.dart';
import 'package:zadrya/features/backup/domain/import_plan.dart';
import 'package:zadrya/features/backup/domain/incoming_journal.dart';
import 'package:zadrya/features/backup/domain/pwj/dataset_pwj_catalog.dart';
import 'package:zadrya/features/dataset/application/active_dataset.dart';
import 'package:zadrya/features/onboarding/application/app_database_provider.dart';
import 'package:zadrya/features/onboarding/application/launch_controller.dart';

export 'package:zadrya/features/backup/data/import_writer.dart'
    show ImportWording;
export 'package:zadrya/features/backup/domain/import_flow_state.dart';

part 'import_flow.g.dart';

/// The system's file picker; tests override it.
@Riverpod(keepAlive: true)
ImportFilePicker importFilePicker(Ref ref) => const SystemImportFilePicker();

/// Makes the reader of one import, over the export schema of the assets.
@Riverpod(keepAlive: true)
Future<ImportReader> Function() importReaderFactory(Ref ref) =>
    () async => ImportReader(schema: await loadExportSchema(rootBundle));

/// Makes the writer of one import, over the open database.
@Riverpod(keepAlive: true)
ImportWriter Function() importWriterFactory(Ref ref) =>
    () => ImportWriter(ref.read(appDatabaseProvider));

/// Makes the writer of an import that ends the onboarding, over the database
/// the launch opened (docs/adr/0051-onboarding-import.md).
@Riverpod(keepAlive: true)
ImportWriter Function() onboardingImportWriterFactory(Ref ref) =>
    () => ImportWriter(ref.read(onboardingDatabaseProvider));

/// What the import that ended the onboarding did, until the user has been told
/// (docs/adr/0051-onboarding-import.md); null when there is nothing to tell.
/// The launch goes on to the tabs, so the screens of the import are gone by
/// then.
@Riverpod(keepAlive: true)
class LastOnboardingImport extends _$LastOnboardingImport {
  @override
  ImportSummary? build() => null;

  /// Records [summary], for a screen to tell.
  // A setter would read as if the widgets could set it.
  // ignore: use_setters_to_change_properties
  void tell(ImportSummary summary) => state = summary;

  /// The user has been told, or a wipe starts.
  void dismiss() => state = null;
}

/// One import, from the pick to its end, with the journal data it holds.
final class _Import {
  new({required this.endsOnboarding});

  /// Whether it is the import of the first launch (ADR 0051). Fixed when the
  /// user picks the file, so that it goes with the import.
  final bool endsOnboarding;

  ImportWriter? writer;

  /// The encrypted file, until its password opens it.
  EncryptedImport? encrypted;

  /// The content of the file, once read.
  IncomingJournal? journal;

  /// The preview shown.
  ImportPreview? preview;

  /// The write under way.
  Future<void>? writing;

  void clear() {
    encrypted = null;
    journal = null;
    preview = null;
  }
}

/// The import of UC-12, step by step (docs/adr/0050-import-flow.md): the
/// screens show its state and call its actions. An action that does not fit
/// the state does nothing, so a second tap is harmless; none throws for what
/// happens to the file, the journal or the device.
///
/// Picked while the launch waits at the choice of the onboarding, an import
/// ends the onboarding (docs/adr/0051-onboarding-import.md): it is only a
/// merge, its last step also opens the tabs, and its summary goes to
/// [lastOnboardingImportProvider] instead of an [ImportFlowDone].
///
/// Kept alive, so that an import its screen left still deletes the picker's
/// copy and is still stopped by a wipe. The screen calls [cancel] when it
/// closes.
@Riverpod(keepAlive: true)
class ImportFlow extends _$ImportFlow {
  late WorkInFlight _work;
  _Import? _current;

  /// How long [pick] waits for the system to copy the file of a lost pick
  /// before it says that the picker is busy.
  @visibleForTesting
  Duration lostPickWait = const Duration(seconds: 10);

  /// The picks whose copy the system is writing.
  final _copying = <Future<void>>{};

  /// The writers of this import and of cancelled ones that have not ended.
  final _writers = <ImportWriter>{};

  @override
  ImportFlowState build() {
    final work = _work = ref.watch(workInFlightProvider);
    ref
      ..onDispose(work.register(_stop))
      ..onDispose(_drop);
    return const ImportFlowIdle();
  }

  /// Lets the user pick a file and reads it, up to the preview of a merge, the
  /// password or a refusal. Not while an import is being read, planned or
  /// written, nor during a wipe.
  Future<void> pick() async {
    if (_work.isHeld || _isBusy) return;
    _drop();
    final import = _current = _Import(endsOnboarding: _isOnboarding);
    state = const ImportFlowPicking();
    final picker = ref.read(importFilePickerProvider);
    ImportOpening? opening;
    try {
      // The sweep of the start would delete the new copy (ADR 0044).
      await ref.read(exportStartupSweepProvider.future);
      if (!_isCurrent(import)) return;
      // A file still copied for a lost pick would come as the answer of this
      // one (ADR 0050).
      await ref
          .read(lostPickSweepProvider.future)
          .timeout(
            lostPickWait,
            onTimeout: () => throw const ImportPickException(isBusy: true),
          );
      if (!_isCurrent(import)) return;
      // Left by a pick that never answered.
      await picker.deleteCopies();
      if (!_isCurrent(import)) return;
      final picked = await _pickFrom(picker, import);
      if (!_isCurrent(import)) return;
      if (picked != null) {
        state = const ImportFlowReading();
        opening = await _open(picked, import);
      }
    } on ImportPickException catch (error) {
      _end(
        import,
        ImportFlowFailed(
          error.isBusy
              ? ImportFlowProblem.pickerBusy
              : ImportFlowProblem.picking,
        ),
      );
    } on Object {
      _end(import, const ImportFlowFailed(ImportFlowProblem.reading));
    } finally {
      // Whatever happened. A cancelled import leaves the copies of a later one
      // alone: its own is deleted where it was picked or read.
      if (_isCurrent(import) || _current == null) await picker.deleteCopies();
    }
    if (!_isCurrent(import)) return;
    switch (opening) {
      case null:
        _end(import, const ImportFlowIdle());
      case ImportRead(:final journal):
        import.journal = journal;
        await _plan(import, ImportMode.merge);
      case ImportNeedsPassword(:final file):
        import.encrypted = file;
        state = ImportFlowPassword(attemptsLeft: file.attemptsLeft);
      case ImportRefused(:final refusal):
        _end(import, ImportFlowRefused(refusal));
    }
  }

  /// Tries [password], exactly as typed. It is only passed on to the key
  /// derivation: no state, field or error keeps it.
  // Not async, so that nothing here holds the password while the file is read.
  Future<void> submitPassword(String password) {
    final import = _acting();
    final file = import?.encrypted;
    if (import == null || file == null || state is! ImportFlowPassword) {
      return Future.value();
    }
    state = const ImportFlowDecrypting();
    return _decrypted(import, file, file.tryPassword(password));
  }

  /// Makes the preview of an import by [mode], from a preview by the other
  /// one, from a refused merge, or again after a failure. An import that ends
  /// the onboarding is never a replace.
  Future<void> choose(ImportMode mode) async {
    final import = _acting();
    if (import == null) return;
    if (import.endsOnboarding && mode != ImportMode.merge) return;
    final canChoose = switch (state) {
      ImportFlowPreview(:final plan) => plan.mode != mode,
      ImportFlowMergeRefused() => mode == ImportMode.replace,
      ImportFlowFailed(:final keepsFile) => keepsFile,
      _ => false,
    };
    if (canChoose) await _plan(import, mode);
  }

  /// Answers every question of [seen], the preview the user read: the doses of
  /// [ImportPlan.plannedHereTakenInFile] whose ids are in [taken] were taken,
  /// the others stay planned. The new preview includes the answers; when the
  /// journal changed so that the questions did too, it asks them again. Does
  /// nothing when [seen] is no longer the state.
  ///
  /// Throws an [ArgumentError] for an id that is not one of the questions.
  Future<void> answer(ImportFlowPreview seen, Set<String> taken) async {
    final import = _acting();
    if (import == null || !identical(seen, state)) return;
    final questions = seen.plan.plannedHereTakenInFile;
    if (!questions.map((dose) => dose.id).toSet().containsAll(taken)) {
      throw ArgumentError('not a dose the preview asks about');
    }
    if (questions.isEmpty) return;
    await _plan(
      import,
      seen.plan.mode,
      taken: Set.unmodifiable(taken),
      asked: questions,
    );
  }

  /// Writes the import of [seen], the preview the user read, once its questions
  /// are answered. Does nothing when [seen] is no longer the state, so a second
  /// tap never confirms a preview that took its place. [wording] words what
  /// goes into notes, in the user's language.
  Future<void> confirm(ImportFlowPreview seen, ImportWording wording) async {
    final import = _acting();
    final preview = import?.preview;
    if (import == null ||
        preview == null ||
        !identical(seen, state) ||
        !seen.canConfirm) {
      return;
    }
    state = ImportFlowWriting(seen.plan.mode);
    await (import.writing = _write(import, preview, wording));
  }

  /// Leaves the import and drops all it holds. Nothing is written, unless the
  /// import is just being committed: it then ends as done, and so does the
  /// onboarding it ends.
  Future<void> cancel() async {
    // A screen that goes with the whole app cancels after the flow is gone.
    if (!ref.mounted) return;
    final import = _current;
    if (import != null && state is ImportFlowWriting) {
      await import.writer?.stop();
      await import.writing;
      // It may have failed, or found another journal, just before the stop.
      _end(import, const ImportFlowIdle());
      return;
    }
    _drop();
    state = const ImportFlowIdle();
  }

  bool get _isBusy => switch (state) {
    ImportFlowPicking() ||
    ImportFlowReading() ||
    ImportFlowDecrypting() ||
    ImportFlowPlanning() ||
    ImportFlowWriting() => true,
    _ => false,
  };

  /// Whether the launch waits at the choice between an import and starting
  /// fresh, which it only reaches after the welcome screen.
  bool get _isOnboarding => ref.read(launchControllerProvider) is LaunchChoice;

  /// The import an action of the user is about. One whose launch has moved on
  /// since the pick ends here: what began in the onboarding never goes on from
  /// Settings, nor the other way round.
  _Import? _acting() {
    final import = _current;
    if (import == null || import.endsOnboarding == _isOnboarding) return import;
    // A write is only ended by itself or by [cancel].
    if (state is! ImportFlowWriting) _end(import, const ImportFlowIdle());
    return null;
  }

  bool _isCurrent(_Import import) => identical(_current, import);

  /// The copy the user picked for [import], or null when there is none or the
  /// import was left meanwhile.
  Future<PickedImport?> _pickFrom(
    ImportFilePicker picker,
    _Import import,
  ) async {
    final copied = Completer<void>();
    try {
      final picked = await picker.pick(
        onCopying: () => _copying.add(copied.future),
      );
      if (_isCurrent(import)) return picked;
      await picked?.delete();
      return null;
    } finally {
      _copying.remove(copied.future);
      copied.complete();
    }
  }

  /// Reads the copy [picked] and deletes it as soon as its bytes are in memory;
  /// null when [import] was left before that.
  Future<ImportOpening?> _open(PickedImport picked, _Import import) async {
    final reader = ref.read(importReaderFactoryProvider)();
    final zone = ref.read(deviceTimeZoneProvider).current();
    final dataset = ref.read(activeDatasetProvider.future);
    final clock = ref.read(clockProvider);
    try {
      await Future.wait([reader, zone, dataset]);
      final DeviceZone(id: zoneId, :isFallback) = await zone;
      if (!_isCurrent(import)) return null;
      return await (await reader).open(
        ImportFile(
          length: picked.file.length,
          read: () async {
            try {
              return await picked.file.read();
            } finally {
              await picked.delete();
            }
          },
        ),
        pwj: PwjImportContext(
          zoneId: zoneId,
          zoneIsFallback: isFallback,
          importedAt: clock.now(),
          catalog: DatasetPwjCatalog(await dataset),
        ),
      );
    } finally {
      // Also when it was never read. [pick] deletes every copy later, but that
      // can fail where this does not.
      await picked.delete();
    }
  }

  Future<void> _decrypted(
    _Import import,
    EncryptedImport file,
    Future<PasswordOutcome> trying,
  ) async {
    PasswordOutcome? outcome;
    try {
      outcome = await trying;
    } on Object {
      // An isolate that did not start, for example: the file is not to blame.
    }
    if (!_isCurrent(import)) return;
    ImportFlowPassword again(ImportPasswordProblem problem) =>
        ImportFlowPassword(attemptsLeft: file.attemptsLeft, problem: problem);
    switch (outcome) {
      case null:
        state = again(ImportPasswordProblem.failed);
      case ImportWrongPassword():
        state = again(ImportPasswordProblem.notOpened);
      case ImportRefused(:final refusal)
          when refusal.kind == ImportRefusalKind.outOfMemory:
        state = again(ImportPasswordProblem.outOfMemory);
      case ImportRefused(:final refusal):
        _end(import, ImportFlowRefused(refusal));
      case ImportRead(:final journal):
        import
          ..encrypted = null
          ..journal = journal;
        await _plan(import, ImportMode.merge);
    }
  }

  /// Shows the preview of [import] by [mode], with the doses [taken] confirmed
  /// in answer to the questions [asked].
  Future<void> _plan(
    _Import import,
    ImportMode mode, {
    Set<String> taken = const {},
    List<PlannedHereTaken>? asked,
  }) async {
    state = ImportFlowPlanning(mode);
    final before = import.preview;
    import.preview = null;
    final ImportFlowState next;
    try {
      final writer = import.writer ??= _newWriter(import);
      final journal = import.journal!;
      ImportPreview? preview;
      var stands = false;
      try {
        preview = await writer.preview(journal, mode, taken: taken);
        stands =
            asked != null &&
            asksTheSame(asked, preview.plan.plannedHereTakenInFile);
      } on ImportQuestionOutdated {
        // Asked again below.
      }
      if (!_isCurrent(import)) return;
      if (asked != null && !stands) {
        preview = await writer.preview(journal, mode);
        if (!_isCurrent(import)) return;
      }
      import.preview = preview;
      next = ImportFlowPreview(
        preview!.plan,
        taken: stands ? taken : const {},
        answered: stands,
        journalChanged:
            asked != null &&
            !(stands && before != null && preview.isOfSameJournalAs(before)),
      );
    } on ImportJournalDamaged catch (error) {
      if (_isCurrent(import)) {
        // A refused merge offers a replace, which the onboarding has not.
        state = import.endsOnboarding
            ? const ImportFlowFailed(ImportFlowProblem.planning)
            : ImportFlowMergeRefused(error.unreadable);
      }
      return;
    } on Object {
      if (_isCurrent(import)) {
        state = const ImportFlowFailed(ImportFlowProblem.planning);
      }
      return;
    }
    state = next;
  }

  Future<void> _write(
    _Import import,
    ImportPreview preview,
    ImportWording wording,
  ) async {
    import.preview = null;
    final ImportOutcome? outcome;
    try {
      outcome = import.endsOnboarding
          ? await _endOnboarding(import, preview, wording)
          : await import.writer!.write(preview, wording: wording);
    } on ImportStopped {
      _end(import, const ImportFlowIdle());
      return;
    } on Object {
      if (_isCurrent(import)) {
        state = const ImportFlowFailed(ImportFlowProblem.writing);
      }
      return;
    }
    if (!_isCurrent(import)) return;
    switch (outcome) {
      case null:
        _end(import, const ImportFlowIdle());
      case ImportWritten() when import.endsOnboarding:
        // Not done: the next import, from Settings, would start with it.
        _end(import, const ImportFlowIdle());
      case ImportWritten(:final plan):
        _end(import, ImportFlowDone(ImportSummary.of(plan)));
      case ImportJournalChanged(:final preview):
        import.preview = preview;
        state = ImportFlowPreview(preview.plan, journalChanged: true);
    }
  }

  /// Writes [preview] and the end of the onboarding in one transaction, and
  /// lets the launch go on. Null when the launch waits for no import any more:
  /// nothing was written.
  Future<ImportOutcome?> _endOnboarding(
    _Import import,
    ImportPreview preview,
    ImportWording wording,
  ) async {
    ImportOutcome? outcome;
    await ref.read(launchControllerProvider.notifier).finishWithImport((
      markDone,
    ) async {
      final written = outcome = await import.writer!.write(
        preview,
        wording: wording,
        alongside: markDone,
        keepNamesHidden: true,
      );
      if (written is! ImportWritten) return false;
      // Before the launch goes on, for the first screen it shows.
      if (_isCurrent(import)) {
        ref
            .read(lastOnboardingImportProvider.notifier)
            .tell(ImportSummary.of(written.plan));
      }
      return true;
    });
    return outcome;
  }

  ImportWriter _newWriter(_Import import) {
    final writer = ref.read(
      import.endsOnboarding
          ? onboardingImportWriterFactoryProvider
          : importWriterFactoryProvider,
    )();
    _writers.add(writer);
    return writer;
  }

  /// Ends [import] in [end], unless it was left before.
  void _end(_Import import, ImportFlowState end) {
    if (!_isCurrent(import)) return;
    _drop();
    state = end;
  }

  /// Leaves the current import: what still runs of it ends unseen, and the
  /// journal data it held goes.
  void _drop() {
    final import = _current;
    _current = null;
    // Only for the memory: what still runs of the import checks that it is the
    // current one, but keeps it alive until it ends.
    import?.clear();
    if (import?.writer case final writer?) {
      unawaited(writer.stop().whenComplete(() => _writers.remove(writer)));
    }
  }

  /// Ends the import for a wipe ([StopWork]) and deletes the picker's copies.
  ///
  /// It waits for a copy the system is writing and for the writer, but not for
  /// a picker that is open, which may never answer, nor for a file being read,
  /// decrypted or planned: those only work in memory.
  Future<void> _stop() async {
    final picker = ref.read(importFilePickerProvider);
    final ending = [..._copying, for (final writer in _writers) writer.stop()];
    _drop();
    state = const ImportFlowIdle();
    ref.read(lastOnboardingImportProvider.notifier).dismiss();
    await Future.wait(ending);
    await picker.deleteCopies();
  }
}
