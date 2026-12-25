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

/// What the `wipe-pending` marker holds while the wipe is under way. Only
/// exactly this authorizes a wipe ([isPendingWipeMarker]).
const pendingWipeMarker = 'pending';

/// What the marker holds once the wipe is over, completed or cancelled. It
/// is written over [pendingWipeMarker], durably, before the file is removed:
/// a power loss can undo the removal, and the marker that comes back must
/// not wipe the journal written since (ADR 0043). Both have one length, so
/// that one overwrites the other in place and the file is never truncated.
const retiredWipeMarker = 'retired';

/// Whether a marker that holds [bytes] authorizes a wipe: only the exact
/// [pendingWipeMarker] does.
///
/// Every other content is a write cut short by a power loss, and not pending
/// is the right side for each: the first write is durable before the key is
/// touched, so if it was cut short nothing had been deleted yet, and a
/// retirement only starts once the wipe is over.
bool isPendingWipeMarker(List<int> bytes) =>
    String.fromCharCodes(bytes) == pendingWipeMarker;

/// What a wipe could not take away of the widgets, outside the encrypted
/// database. It never holds the wipe back, and the user is always told.
enum WidgetRemains {
  /// Nothing.
  none,

  /// The unencrypted file of the iOS widgets may be left, where this build
  /// cannot reach it (ADR 0057).
  file,

  /// An Android widget may still show the last drawing, with the name and the
  /// time of a dose: the system did not take a new one (ADR 0058).
  drawing,
}

/// The operations the UC-14 wipe is made of (docs/adr/0043-wiping-all-data.md),
/// implemented on the platform in the data layer and by fakes in tests.
///
/// Each operation is idempotent and throws only [InitializationFailure]s.
abstract interface class WipePorts {
  /// What the key store holds. Reads it; creates and deletes nothing.
  Future<StoredKeyState> storedKeyState();

  /// Whether the database file certainly cannot be read with the stored key:
  /// another key, or damage in what the start reads (ADR 0061). False for a
  /// file that the start could read and for any failure that does not prove
  /// it, such as a read the system refused. Called only with
  /// the database closed; changes nothing.
  Future<bool> isDatabaseUnreadable();

  /// Closes the database if it is open, so that nothing reads or writes it
  /// any more and its files can be deleted.
  Future<void> closeDatabase();

  /// Whether the `wipe-pending` marker exists and holds exactly
  /// [pendingWipeMarker]. Creates nothing. Throws when that cannot be read:
  /// an unknown state is never "no wipe pending".
  Future<bool> isWipePending();

  /// Writes the `wipe-pending` marker, holding [pendingWipeMarker], next to
  /// the database, durably. Called only with the database closed.
  Future<void> markWipePending();

  /// Deletes the stored key, whatever it holds. Called only while the
  /// `wipe-pending` marker exists.
  Future<void> deleteKey();

  /// Deletes every private file but the two markers: the database and its
  /// side files, the rest of Application Support, and the temporary, cache
  /// and documents contents. Called only once no key is stored and the
  /// database is closed.
  ///
  /// Answers what may be left of the widgets, where waiting for another process
  /// would not help or could lock the user out: the wipe ends, and says so
  /// ([WipeCompleted.left]).
  Future<WidgetRemains> deletePrivateFiles();

  /// Changes the icon of the app back to the main one, and answers whether it
  /// is the one in use afterwards. Called only once the files are gone. Where
  /// the system closes the app a moment after the change, it first leaves a
  /// note for the next start that the wipe was completed (ADR 0059); a note
  /// that cannot be written changes nothing.
  Future<bool> resetAppIcon();

  /// Removes the `onboarding-pending` marker, then retires the
  /// `wipe-pending` marker ([retiredWipeMarker], durably) and removes it.
  /// Called only once no key and no database file are left. Throws when the
  /// marker could not be retired; a retired marker that could not be removed
  /// is no failure ([discardRetiredMarker]).
  Future<void> clearWipeMarkers();

  /// Retires and removes the `wipe-pending` marker alone, if there is one,
  /// when a valid key is still stored: nothing was wiped. Called only
  /// then. Throws when the marker could not be retired, so it may still be
  /// pending.
  Future<void> abandonWipe();

  /// Retires a marker that is not pending again, synced, and then removes it:
  /// one left by a removal that failed or that a power loss undid, whose
  /// retired content may never have reached the disk. Throws, without
  /// removing it, when that write fails. Never called while a wipe is
  /// pending.
  Future<void> discardRetiredMarker();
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

  /// Change the icon back to the main one. This step never fails the wipe
  /// ([WipeCompleted.iconNotReset]).
  icon,

  /// Remove the `onboarding-pending` and `wipe-pending` markers.
  markers,
}

/// The outcome of [DataWipe.wipe].
@immutable
sealed class WipeOutcome {
  const new();
}

/// Everything was deleted: the key, the files and the markers. With something
/// [left], everything the app can reach.
final class WipeCompleted extends WipeOutcome {
  /// Creates the outcome.
  const new({this.left = WidgetRemains.none, this.iconNotReset = false});

  /// What may be left of the widgets. The user must be told, and never that
  /// everything was deleted.
  final WidgetRemains left;

  /// Whether the app may still have the icon the user chose. It is no private
  /// data, so the wipe is over, but it shows that the app was changed: the
  /// user must be told (ADR 0059).
  final bool iconNotReset;

  @override
  bool operator ==(Object other) =>
      other is WipeCompleted &&
      other.left == left &&
      other.iconNotReset == iconNotReset;

  @override
  int get hashCode => Object.hash(WipeCompleted, left, iconNotReset);

  @override
  String toString() =>
      'WipeCompleted(left: ${left.name}, iconNotReset: $iconNotReset)';
}

/// The wipe stopped at [step] before the key was deleted, and a valid key
/// was read back: nothing was deleted and the `wipe-pending` marker was
/// retired, so the data is intact and readable.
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

/// The wipe was asked for because the journal could not be read, and just
/// before its marker was written that was no longer certain: what was lost is
/// back or could not be confirmed ([failure] is null), or the key store does
/// not answer. Nothing was written or deleted, since the journal may still
/// open (ADR 0043, ADR 0061); the database is closed, and the next start opens
/// it.
final class WipeNotStarted extends WipeOutcome {
  /// Creates the outcome.
  const new(this.loss, [this.failure]);

  /// What the wipe was asked for because of.
  final JournalLoss loss;

  /// Why the key could not be read, or null when it was read.
  final InitializationFailure? failure;

  @override
  bool operator ==(Object other) =>
      other is WipeNotStarted &&
      other.loss == loss &&
      other.failure?.kind == failure?.kind;

  @override
  int get hashCode => Object.hash(WipeNotStarted, loss, failure?.kind);

  @override
  String toString() => 'WipeNotStarted(${loss.name}, $failure)';
}

/// The wipe stopped at [step], and the data cannot be called intact: part of
/// it may be gone, or the next start may delete it. If the `wipe-pending`
/// marker was written it stays, and the next start finishes the wipe; if it
/// could not be, on a device whose key was already lost, the start stops at
/// [KeyMissingForExistingDatabase], which offers the wipe again. Once [step]
/// is past [WipeStep.key], the key is gone and the data is unreadable.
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
///
/// Work in flight ends before the database closes. Work that may still go on
/// delays neither the key nor the files, but the marker then stays, since
/// that work could write a file after they were deleted.
final class DataWipe {
  /// Creates the machine over [_ports]. [endWork] ends the work in flight
  /// that could write a file, and answers whether it is certain that it has
  /// ended; it never throws. Without it there is no such work.
  new(this._ports, {Future<bool> Function()? endWork})
    : _endWork = endWork ?? _noWork;

  final WipePorts _ports;
  final Future<bool> Function() _endWork;

  static Future<bool> _noWork() async => true;

  /// Wipes everything, at the user's confirmed request. [onStep] is told
  /// when each step starts.
  ///
  /// A wipe an earlier run left pending is only finished: its marker is not
  /// written again and it is never cancelled, since its key may be gone.
  /// Otherwise a failure cancels the wipe ([WipeCancelled]) as long as a
  /// valid key is read back and no pending marker can remain; in any other
  /// case it is [WipeUnfinished].
  ///
  /// With [loss] the user asked for it because the journal could not be read.
  /// What was lost is then checked once more, after the work ended and the
  /// database closed and right before the marker is written, so that the
  /// answer is not an old one. The wipe only goes on if it is still lost
  /// ([WipeNotStarted] otherwise).
  Future<WipeOutcome> wipe({
    JournalLoss? loss,
    void Function(WipeStep step)? onStep,
  }) async {
    var step = WipeStep.closeDatabase;
    void start(WipeStep next) {
      step = next;
      onStep?.call(next);
    }

    final bool resumed;
    try {
      resumed = await _ports.isWipePending();
    } on InitializationFailure catch (failure) {
      return WipeUnfinished(WipeStep.marker, failure);
    }
    final workEnded = await _endWork();
    try {
      start(WipeStep.closeDatabase);
      await _ports.closeDatabase();
      if (!resumed) {
        if (loss != null) {
          final notStarted = await _noLongerLost(loss);
          if (notStarted != null) return notStarted;
        }
        start(WipeStep.marker);
        await _ports.markWipePending();
      }
      start(WipeStep.key);
      final kept = await _deleteKey();
      if (kept != null) throw kept;
    } on InitializationFailure catch (failure) {
      return resumed
          ? WipeUnfinished(step, failure)
          : await _cancel(step, failure);
    }
    try {
      start(WipeStep.files);
      final left = await _ports.deletePrivateFiles();
      if (!workEnded) throw const WorkStillRunning();
      start(WipeStep.icon);
      final iconReset = await _resetIcon();
      start(WipeStep.markers);
      await _ports.clearWipeMarkers();
      return WipeCompleted(left: left, iconNotReset: !iconReset);
    } on InitializationFailure catch (failure) {
      return WipeUnfinished(step, failure);
    }
  }

  /// Why a wipe asked for because of [loss] must not go on: what was lost is
  /// back or cannot be confirmed, or the key store does not answer. Null when
  /// it is still lost.
  ///
  /// A database is only unreadable with a valid key: without one something
  /// else is wrong than what the user was told, and the start says what.
  Future<WipeNotStarted?> _noLongerLost(JournalLoss loss) async {
    try {
      final hasKey = await _ports.storedKeyState() == StoredKeyState.valid;
      final stillLost = switch (loss) {
        JournalLoss.key => !hasKey,
        JournalLoss.database => hasKey && await _ports.isDatabaseUnreadable(),
      };
      return stillLost ? null : WipeNotStarted(loss);
    } on InitializationFailure catch (failure) {
      return WipeNotStarted(loss, failure);
    }
  }

  /// Finishes a wipe an earlier run left part way. Without a pending one it
  /// only retires a retired marker again, synced, and removes it, if there is
  /// one. If that write fails the marker is not removed; it is harmless, so
  /// either failure is ignored and the next start tries again.
  /// [onStart] is told when a pending wipe is found. Returns the outcome of
  /// that wipe, or null when none was pending.
  ///
  /// Throws the [InitializationFailure] of the step that failed; the marker
  /// then stays, and the caller must not create a key or open the database.
  Future<WipeCompleted?> finishPending({void Function()? onStart}) async {
    if (!await _ports.isWipePending()) {
      try {
        await _ports.discardRetiredMarker();
      } on InitializationFailure {
        // See above.
      }
      return null;
    }
    onStart?.call();
    final workEnded = await _endWork();
    await _ports.closeDatabase();
    final kept = await _deleteKey();
    if (kept != null) throw kept;
    final left = await _ports.deletePrivateFiles();
    if (!workEnded) throw const WorkStillRunning();
    final iconReset = await _resetIcon();
    await _ports.clearWipeMarkers();
    return WipeCompleted(left: left, iconNotReset: !iconReset);
  }

  /// Changes the icon back, after everything private is gone and before the
  /// markers go. Android closes the app a moment after the change, most likely
  /// once the wipe is over: the ports leave a note for the next start, which
  /// tells the outcome then. If the app ends before the markers are gone, the
  /// next start finishes the wipe and tells it. A failure is only told, never
  /// thrown: an icon must not lock the user out of the app (ADR 0059).
  Future<bool> _resetIcon() async {
    try {
      return await _ports.resetAppIcon();
    } on InitializationFailure {
      return false;
    }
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

  /// The outcome of a [wipe] that an unexpected error stopped at [step],
  /// read from the device, since the error says nothing about it:
  /// [WipeCancelled] only when no wipe is pending and a valid key is read
  /// back, else [WipeUnfinished]. Changes nothing and never throws.
  Future<WipeOutcome> interrupted(
    WipeStep step,
    InitializationFailure failure,
  ) async {
    try {
      if (!await _ports.isWipePending() &&
          await _ports.storedKeyState() == StoredKeyState.valid) {
        return WipeCancelled(step, failure);
      }
    } on Object {
      // Unknown, so the data cannot be called intact.
    }
    return WipeUnfinished(step, failure);
  }

  /// The outcome of a wipe that stopped at [step] before it deleted any
  /// file. It is [WipeCancelled] only when a valid key is read back, so the
  /// data is readable, and the marker was retired, so no start wipes it.
  ///
  /// Without a valid key, or when that cannot be read, the marker is left as
  /// it is: there may be nothing to save, and the next start finishes the
  /// wipe if the marker was written.
  Future<WipeOutcome> _cancel(
    WipeStep step,
    InitializationFailure failure,
  ) async {
    try {
      if (await _ports.storedKeyState() != StoredKeyState.valid) {
        return WipeUnfinished(step, failure);
      }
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
