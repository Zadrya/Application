// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:meta/meta.dart';
import 'package:zadrya/features/onboarding/domain/initialization_failure.dart';

/// What the key store holds.
enum StoredKeyState {
  /// No key is stored.
  absent,

  /// A value that parses as a key is stored.
  valid,

  /// A value is stored, but it is not a key (a corrupted item).
  malformed,
}

/// The operations the UC-14 wipe is made of (docs/adr/0043-wiping-all-data.md),
/// implemented on the platform in the data layer and by fakes in tests.
///
/// Each operation is idempotent and throws only [InitializationFailure]s.
abstract interface class WipePorts {
  /// What the key store holds. Reads it; creates and deletes nothing.
  Future<StoredKeyState> storedKeyState();

  /// Closes the database if it is open, so that nothing reads or writes it
  /// any more and its files can be deleted.
  Future<void> closeDatabase();

  /// Whether the `wipe-pending` marker exists. Creates nothing.
  Future<bool> isWipePending();

  /// Writes the `wipe-pending` marker next to the database, durably. Called
  /// only with the database closed.
  Future<void> markWipePending();

  /// Deletes the stored key, whatever it holds. Called only while the
  /// `wipe-pending` marker exists.
  Future<void> deleteKey();

  /// Deletes every private file but the two markers: the database and its
  /// side files, the rest of Application Support, and the temporary, cache
  /// and documents contents. Called only once no key is stored and the
  /// database is closed.
  Future<void> deletePrivateFiles();

  /// Removes the `onboarding-pending` marker, then the `wipe-pending`
  /// marker, last. Called only once no key and no database file are left.
  Future<void> clearWipeMarkers();

  /// Removes the `wipe-pending` marker alone, when the key could not be
  /// deleted and is still stored: nothing was wiped. Called only then.
  Future<void> abandonWipe();
}

/// The steps of the wipe, in the order they run (ADR 0043).
enum WipeStep {
  /// Close the database.
  closeDatabase,

  /// Write the `wipe-pending` marker.
  marker,

  /// Delete the key, and check the store no longer holds it.
  key,

  /// Delete the database and every other private file.
  files,

  /// Remove the `onboarding-pending` and `wipe-pending` markers.
  markers,
}

/// The outcome of [DataWipe.wipe].
@immutable
sealed class WipeOutcome {
  const new();
}

/// Everything was deleted: the key, the files and the markers.
final class WipeCompleted extends WipeOutcome {
  /// Creates the outcome.
  const new();

  @override
  bool operator ==(Object other) => other is WipeCompleted;

  @override
  int get hashCode => (WipeCompleted).hashCode;

  @override
  String toString() => 'WipeCompleted()';
}

/// The wipe stopped at [step] before the key was deleted, and the key is
/// still stored: nothing was deleted and the `wipe-pending` marker was
/// removed again, so the data is intact and readable.
final class WipeCancelled extends WipeOutcome {
  /// Creates the outcome.
  const new(this.step, this.failure);

  /// The step that failed.
  final WipeStep step;

  /// Why.
  final InitializationFailure failure;

  @override
  bool operator ==(Object other) =>
      other is WipeCancelled &&
      other.step == step &&
      other.failure.kind == failure.kind;

  @override
  int get hashCode => Object.hash(step, failure.kind);

  @override
  String toString() => 'WipeCancelled(${step.name}, $failure)';
}

/// The wipe stopped at [step] and the `wipe-pending` marker stays, so the
/// next start finishes it. Once [step] is past [WipeStep.key], the key is
/// gone and the data is unreadable.
final class WipeUnfinished extends WipeOutcome {
  /// Creates the outcome.
  const new(this.step, this.failure);

  /// The step that failed.
  final WipeStep step;

  /// Why.
  final InitializationFailure failure;

  @override
  bool operator ==(Object other) =>
      other is WipeUnfinished &&
      other.step == step &&
      other.failure.kind == failure.kind;

  @override
  int get hashCode => Object.hash(step, failure.kind);

  @override
  String toString() => 'WipeUnfinished(${step.name}, $failure)';
}

/// The UC-14 wipe (docs/SPEC.md, UC-14; docs/adr/0043-wiping-all-data.md) as
/// a state machine over [WipePorts].
///
/// The order makes every interruption safe: the `wipe-pending` marker is
/// written before the key is deleted, the key is deleted before any file, so
/// the data is unreadable from then on, and the markers are removed last,
/// so a wipe killed part way is finished by the next start
/// ([finishPending]), which never creates a key while the marker exists.
final class DataWipe {
  /// Creates the machine over [_ports].
  new(this._ports);

  final WipePorts _ports;

  /// Wipes everything, at the user's confirmed request. [onStep] is told
  /// when each step starts.
  ///
  /// Until the key is deleted, a failure cancels the wipe and leaves the
  /// data intact ([WipeCancelled]), unless the key store can no longer tell
  /// whether the key is still there; from then on a failure leaves the
  /// marker for the next start ([WipeUnfinished]).
  Future<WipeOutcome> wipe({void Function(WipeStep step)? onStep}) async {
    var step = WipeStep.closeDatabase;
    void start(WipeStep next) {
      step = next;
      onStep?.call(next);
    }

    try {
      start(WipeStep.closeDatabase);
      await _ports.closeDatabase();
    } on InitializationFailure catch (failure) {
      // Nothing was written yet.
      return WipeCancelled(step, failure);
    }
    try {
      start(WipeStep.marker);
      await _ports.markWipePending();
      start(WipeStep.key);
      final kept = await _deleteKey();
      if (kept != null) return await _abandon(WipeStep.key, kept);
    } on InitializationFailure catch (failure) {
      // A marker that may be half written is removed again, since the key
      // was not touched. After a key store failure whose result cannot be
      // read back, the key may be gone: the marker stays, so that the next
      // start finishes the wipe instead of finding a database without its
      // key and without a marker.
      if (step == WipeStep.marker) return await _abandon(step, failure);
      return WipeUnfinished(step, failure);
    }
    try {
      start(WipeStep.files);
      await _ports.deletePrivateFiles();
      start(WipeStep.markers);
      await _ports.clearWipeMarkers();
    } on InitializationFailure catch (failure) {
      return WipeUnfinished(step, failure);
    }
    return const WipeCompleted();
  }

  /// Finishes a wipe an earlier run left part way: does nothing without the
  /// `wipe-pending` marker. [onStart] is told when a pending wipe is found.
  ///
  /// Throws the [InitializationFailure] of the step that failed; the marker
  /// then stays, and the caller must not create a key or open the database.
  Future<void> finishPending({void Function()? onStart}) async {
    if (!await _ports.isWipePending()) return;
    onStart?.call();
    await _ports.closeDatabase();
    final kept = await _deleteKey();
    if (kept != null) throw kept;
    await _ports.deletePrivateFiles();
    await _ports.clearWipeMarkers();
  }

  /// Deletes the key and reads the store back. Returns null when no key is
  /// stored any more (also after a delete that reported a failure but left
  /// no key), and the failure when the key is still stored. Throws when the
  /// store cannot be read back, so whether the key is gone is unknown.
  Future<InitializationFailure?> _deleteKey() async {
    InitializationFailure? failure;
    try {
      await _ports.deleteKey();
    } on InitializationFailure catch (error) {
      failure = error;
    }
    if (await _ports.storedKeyState() == StoredKeyState.absent) return null;
    return failure ??
        const KeyStoreUnavailable('the key is still stored after deleting it');
  }

  /// Nothing was deleted and the key is still stored: removes the marker
  /// again. If that fails too, the marker stays and the next start finishes
  /// the wipe the user confirmed.
  Future<WipeOutcome> _abandon(
    WipeStep step,
    InitializationFailure failure,
  ) async {
    try {
      await _ports.abandonWipe();
    } on InitializationFailure {
      return WipeUnfinished(step, failure);
    }
    return WipeCancelled(step, failure);
  }
}

/// Whether the word the user typed, [input], confirms the wipe, against the
/// localized word the screen asks for, [expected] (ADR 0043).
///
/// Both are compared after Unicode default lower-casing
/// ([String.toLowerCase], which does not depend on the locale), and nothing
/// else: no trimming, no Unicode normalization, so a space, a newline or
/// another spelling is another word. An empty [expected] never matches.
bool wipeConfirmationMatches(String input, String expected) =>
    expected.isNotEmpty && input.toLowerCase() == expected.toLowerCase();
