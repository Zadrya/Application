// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:meta/meta.dart';
import 'package:zadrya/features/onboarding/domain/data_wipe.dart';
import 'package:zadrya/features/onboarding/domain/initialization_failure.dart';

export 'package:zadrya/features/onboarding/domain/data_wipe.dart';
export 'package:zadrya/features/onboarding/domain/initialization_failure.dart';

/// The operations the first-launch initialization is made of, implemented on
/// the platform in the data layer and by fakes in tests.
///
/// Each operation is idempotent: running it again after it succeeded, or
/// after the app was killed in the middle of it, leaves the same result.
/// Each throws only [InitializationFailure]s. The operations of the wipe
/// ([WipePorts], ADR 0043) are part of it, since every start finishes a
/// pending wipe first.
abstract interface class InitializationPorts implements WipePorts {
  /// What may be left of the widgets of an earlier journal (ADR 0057, 0058). It
  /// tries once more to take it away, and if it cannot delete the file of the
  /// iOS widgets, notes that for the later starts. Called only while the
  /// onboarding is not done: when the start ends on the welcome screen, so
  /// that a wipe killed before it could say so is still told, and at the end of
  /// every initialization. Never throws.
  Future<WidgetRemains> oldWidgetRemains();

  /// Whether a wipe that an earlier process completed has not been told yet:
  /// Android closes the app a moment after the wipe changed its icon back
  /// (ADR 0059). Called only when the start ends on the welcome screen.
  /// Changes nothing and never throws; what cannot be read is false.
  Future<bool> wasWipeCompleted();

  /// Forgets what [wasWipeCompleted] says, once the user went on. Never
  /// throws.
  Future<void> forgetCompletedWipe();

  /// Whether the database file exists. Creates nothing.
  Future<bool> databaseExists();

  /// Whether the marker of an unfinished onboarding exists, outside the
  /// database (ADR 0015). Creates nothing.
  Future<bool> isOnboardingPending();

  /// Writes the marker of an unfinished onboarding, durably. Called only
  /// when no database exists, before it is created.
  Future<void> markOnboardingPending();

  /// Removes the marker. Called only once the completed onboarding is
  /// recorded in `setting`; does nothing when there is no marker.
  Future<void> clearOnboardingPending();

  /// Deletes a database whose onboarding never completed: its files, then
  /// the marker. Called only when no key is stored and the marker exists
  /// (ADR 0015).
  Future<void> discardUnfinishedDatabase();

  /// Generates a key, stores it and checks that it reads back unchanged.
  /// Called only when no key is stored, no database exists and no wipe is
  /// pending.
  Future<void> createKey();

  /// Reads the stored key back and checks it is a valid key.
  Future<void> verifyStoredKey();

  /// Deletes a stored value that is not a valid key, so a new key can be
  /// created. Called only when no database exists (ADR 0015); never deletes
  /// a valid key.
  Future<void> discardMalformedKey();

  /// Creates the private directories (database, downloaded datasets) if they
  /// are missing and excludes them from cloud backups (ADR 0012).
  Future<void> excludeFromBackup();

  /// Opens the encrypted database with the stored key, creating it when it
  /// does not exist. Never creates an unencrypted database.
  Future<void> openDatabase();

  /// Reads and validates the bundled dataset.
  Future<void> loadBundledDataset();

  /// Chooses the active dataset and records it in `dataset_state`.
  Future<void> recordDatasetState();

  /// Whether the onboarding was completed, read from `setting`.
  Future<bool> isOnboardingDone();

  /// Records in `setting` that the onboarding was completed. Joins the
  /// transaction it is called in, if there is one (ADR 0051).
  Future<void> markOnboardingDone();
}

/// The steps of the first-launch initialization, in the order they run
/// (docs/adr/0013-first-launch.md gives the reasons for the order).
enum InitializationStep {
  /// Finish a wipe an earlier run left part way (ADR 0043); announced only
  /// when one is pending.
  wipe,

  /// Create the key, or reuse and verify the stored one.
  key,

  /// Exclude the private directories from cloud backups.
  backupExclusion,

  /// Create or open the encrypted database.
  database,

  /// Load and validate the bundled dataset.
  bundledDataset,

  /// Choose the active dataset and record it in `dataset_state`.
  datasetState,

  /// Read, and at the end of the onboarding record, that it was completed.
  onboarding,
}

/// Where the key the database uses came from in this run.
enum KeyOrigin {
  /// Generated and stored in this run.
  created,

  /// Already stored: a later launch, a retry, or an iOS reinstall (the
  /// Keychain keeps items after an uninstall).
  existing,
}

/// The outcome of [FirstLaunchInitializer.initialize] or
/// [FirstLaunchInitializer.completeOnboarding].
@immutable
sealed class InitializationResult {
  const new();
}

/// Every step succeeded: the key is stored, the database is open and the
/// active dataset is recorded.
final class InitializationReady extends InitializationResult {
  /// Creates the result.
  const new({required this.keyOrigin, required this.onboardingDone});

  /// Where the key came from.
  final KeyOrigin keyOrigin;

  /// Whether the onboarding was completed, in this or an earlier launch.
  final bool onboardingDone;

  @override
  bool operator ==(Object other) =>
      other is InitializationReady &&
      other.keyOrigin == keyOrigin &&
      other.onboardingDone == onboardingDone;

  @override
  int get hashCode => Object.hash(keyOrigin, onboardingDone);

  @override
  String toString() =>
      'InitializationReady(${keyOrigin.name}, onboardingDone: '
      '$onboardingDone)';
}

/// A step failed; the steps after it did not run.
final class InitializationFailed extends InitializationResult {
  /// Creates the result.
  const new(this.step, this.failure);

  /// The step that failed.
  final InitializationStep step;

  /// Why.
  final InitializationFailure failure;

  @override
  bool operator ==(Object other) =>
      other is InitializationFailed &&
      other.step == step &&
      other.failure.kind == failure.kind;

  @override
  int get hashCode => Object.hash(step, failure.kind);

  @override
  String toString() => 'InitializationFailed(${step.name}, $failure)';
}

/// The UC-01 initialization (docs/SPEC.md, UC-01; ADR 0013) as a state
/// machine over [InitializationPorts].
///
/// [initialize] runs at the end of the welcome screen and at every later
/// start. It derives what to do from what the device holds, so a run that
/// was killed after any step resumes where it stopped:
///
/// 0. wipe: a wipe that an earlier run left part way (the `wipe-pending`
///    marker, ADR 0043) is finished before anything else, and while it is
///    pending nothing else runs: no key is created and no database opened;
/// 1. key: no key and no database creates one; a stored key is reused and
///    verified, also when there is no database (an iOS reinstall); a
///    malformed stored value is replaced only when there is no database
///    (ADR 0015); a database without a key is deleted when its onboarding
///    never completed (the marker exists, ADR 0015), and otherwise fails
///    closed with [KeyMissingForExistingDatabase] and never gets a new key;
/// 2. backup exclusion of the private directories, before anything private
///    is written into them;
/// 3. the encrypted database, created (after the marker of an unfinished
///    onboarding) or opened;
/// 4. the bundled dataset, read and validated;
/// 5. the active dataset, recorded in `dataset_state`;
/// 6. the onboarding setting: read at the end of [initialize] (while it is
///    not done, a file of the widgets left by an earlier journal is deleted
///    then, ADR 0057), written by [completeOnboarding] when the user starts
///    using the app, or together with an import by [completeOnboardingWith].
///    The marker is removed only after the setting is recorded, and a result
///    with `onboardingDone` is only returned once it is gone, so no journal
///    data is ever written to a database that could be deleted.
///
/// Apart from finishing the wipe the user confirmed (step 0), a valid key is
/// never deleted or replaced, a database is only deleted while its
/// onboarding is unfinished, and a failure stops at its step with a typed
/// [InitializationFailed].
final class FirstLaunchInitializer {
  /// Creates the machine over [_ports]. [_endWork] ends the work in flight
  /// before a pending wipe is finished, as in [DataWipe].
  new(this._ports, {this._endWork});

  final InitializationPorts _ports;
  final Future<bool> Function()? _endWork;

  InitializationReady? _ready;

  /// Finishes a pending wipe (step 0), if there is one, and returns null; or
  /// the failure that stopped it, with the marker kept. [onStep] is told
  /// when a pending wipe is found, and [onFinished] what it came to once it is
  /// over. The launch calls it at start, before it decides whether this is a
  /// first launch.
  Future<InitializationFailed?> finishPendingWipe({
    void Function(InitializationStep step)? onStep,
    void Function(WipeCompleted outcome)? onFinished,
  }) async {
    try {
      final outcome = await DataWipe(
        _ports,
        endWork: _endWork,
      ).finishPending(onStart: () => onStep?.call(InitializationStep.wipe));
      if (outcome != null) onFinished?.call(outcome);
      return null;
    } on InitializationFailure catch (failure) {
      return InitializationFailed(InitializationStep.wipe, failure);
    }
  }

  /// Runs steps 0 to 5 and reads step 6. [onStep] is told when each of steps
  /// 1 to 5 starts, and when step 0 finds a pending wipe.
  Future<InitializationResult> initialize({
    void Function(InitializationStep step)? onStep,
  }) async {
    _ready = null;
    final wipeFailed = await finishPendingWipe(onStep: onStep);
    if (wipeFailed != null) return wipeFailed;
    var step = InitializationStep.key;
    void start(InitializationStep next) {
      step = next;
      onStep?.call(next);
    }

    try {
      start(InitializationStep.key);
      final keyOrigin = await _ensureKey();

      start(InitializationStep.backupExclusion);
      await _ports.excludeFromBackup();

      start(InitializationStep.database);
      if (!await _ports.databaseExists()) {
        // Before the file exists, so that a database whose key is lost can
        // only ever be one whose onboarding had not completed (ADR 0015).
        await _ports.markOnboardingPending();
      }
      await _ports.openDatabase();

      start(InitializationStep.bundledDataset);
      await _ports.loadBundledDataset();

      start(InitializationStep.datasetState);
      await _ports.recordDatasetState();

      step = InitializationStep.onboarding;
      final done = await _ports.isOnboardingDone();
      // A crash between recording the setting and removing the marker
      // leaves the marker: remove it before the tabs open.
      if (done) {
        await _ports.clearOnboardingPending();
      } else {
        // No journal could write a file for the widgets yet, so one that is
        // recorded is left from before a wipe, and has to go before this
        // journal can take it for its own (ADR 0057). The database was just
        // written, so there is probably room for the note too. Whether it is
        // gone changes nothing here: the welcome screen tells it.
        await _ports.oldWidgetRemains();
      }
      final ready = InitializationReady(
        keyOrigin: keyOrigin,
        onboardingDone: done,
      );
      return _ready = ready;
    } on InitializationFailure catch (failure) {
      return InitializationFailed(step, failure);
    }
  }

  /// Records that the onboarding was completed (step 6), then removes the
  /// marker of an unfinished onboarding. Only after a successful [initialize]
  /// in this run, so "done" always means that every earlier step succeeded.
  ///
  /// Throws [StateError] when [initialize] has not succeeded.
  Future<InitializationResult> completeOnboarding() async {
    final ready = _ready;
    if (ready == null) {
      throw StateError('completeOnboarding needs a successful initialize');
    }
    try {
      await _ports.markOnboardingDone();
    } on InitializationFailure catch (failure) {
      return InitializationFailed(InitializationStep.onboarding, failure);
    }
    return await _recorded(ready);
  }

  /// Ends the onboarding with an import (docs/adr/0051-onboarding-import.md):
  /// [commit] writes the imported data and calls `markDone` in one
  /// transaction, and says whether it was committed. Only then is the marker
  /// removed. Null when [commit] wrote nothing: the onboarding goes on.
  ///
  /// What [commit] throws is thrown on, with nothing recorded, since its
  /// transaction was rolled back. Once it is committed, a failure to remove
  /// the marker is a result, and [completeOnboarding] is its retry.
  ///
  /// Throws [StateError] when [initialize] has not succeeded.
  Future<InitializationResult?> completeOnboardingWith(
    Future<bool> Function(Future<void> Function() markDone) commit,
  ) async {
    final ready = _ready;
    if (ready == null) {
      throw StateError('completeOnboardingWith needs a successful initialize');
    }
    if (!await commit(_ports.markOnboardingDone)) return null;
    return await _recorded(ready);
  }

  /// Removes the marker, once the completed onboarding is recorded.
  Future<InitializationResult> _recorded(InitializationReady ready) async {
    try {
      await _ports.clearOnboardingPending();
    } on InitializationFailure catch (failure) {
      return InitializationFailed(InitializationStep.onboarding, failure);
    }
    return _ready = InitializationReady(
      keyOrigin: ready.keyOrigin,
      onboardingDone: true,
    );
  }

  Future<KeyOrigin> _ensureKey() async {
    switch (await _ports.storedKeyState()) {
      case StoredKeyState.valid:
        // A later launch, a retry after a later step failed, or an iOS
        // reinstall (key kept by the Keychain, database deleted with the
        // app). Reusing it is safe in every case: it is the only key that can
        // open an existing database, and without a database it protects
        // nothing yet.
        await _ports.verifyStoredKey();
        return KeyOrigin.existing;
      case StoredKeyState.malformed:
        if (await _ports.databaseExists()) {
          // The value may be a damaged copy of the only key that opens the
          // database: never replace it (ADR 0009, ADR 0015).
          throw const StoredKeyMalformed();
        }
        // Without a database the value protects nothing (ADR 0015).
        await _ports.discardMalformedKey();
      case StoredKeyState.absent:
        if (await _ports.databaseExists()) {
          if (!await _ports.isOnboardingPending()) {
            // A new key would not open the database, and the database may
            // hold the journal: fail closed (ADR 0009, ADR 0013). A database
            // from before ADR 0015 has no marker and is kept the same way.
            throw const KeyMissingForExistingDatabase();
          }
          // The onboarding never completed, so the database holds no
          // journal data: typically an Android key write lost with the
          // process before it reached disk (ADR 0015).
          await _ports.discardUnfinishedDatabase();
        }
    }
    await _ports.createKey();
    return KeyOrigin.created;
  }
}
