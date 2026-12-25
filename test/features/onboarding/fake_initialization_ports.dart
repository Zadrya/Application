// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:zadrya/features/onboarding/domain/first_launch_initializer.dart';

/// What a fake device holds between runs of the app: it outlives every
/// [FakeInitializationPorts], as the Keychain and the files outlive a
/// process.
final class FakeDevice {
  /// Creates a device, empty by default (a fresh install).
  new({
    this.hasKey = false,
    this.keyMalformed = false,
    this.hasDatabase = false,
    this.databaseUnreadable = false,
    this.unreadableConfirmed = true,
    this.onboardingDone = false,
    this.onboardingPending = false,
    bool wipePending = false,
    bool wipeRetired = false,
    this.privateFiles = false,
    this.keyKeptOnDelete = false,
  }) : wipeMarker = wipePending
           ? FakeWipeMarker.pending
           : wipeRetired
           ? FakeWipeMarker.retired
           : FakeWipeMarker.absent;

  /// A device on which onboarding is complete, as after a normal first
  /// launch.
  factory onboarded() =>
      FakeDevice(hasKey: true, hasDatabase: true, onboardingDone: true)
        ..excluded = true
        ..datasetRecorded = true;

  /// Whether a key is stored.
  bool hasKey;

  /// Whether the stored value is not a key (a corrupted item); only with
  /// [hasKey].
  bool keyMalformed;

  /// Whether the database file exists.
  bool hasDatabase;

  /// Whether the stored key does not open the database, or the file is
  /// damaged (ADR 0061); only with [hasDatabase].
  bool databaseUnreadable;

  /// Whether the last check of a wipe finds the damage too; false when only
  /// a write of the start meets it (ADR 0061).
  bool unreadableConfirmed;

  /// Whether the private directories are excluded from backups.
  bool excluded = false;

  /// Whether `dataset_state` holds the active dataset.
  bool datasetRecorded = false;

  /// Whether `setting` says the onboarding was completed.
  bool onboardingDone;

  /// Whether the marker of an unfinished onboarding exists (ADR 0015).
  bool onboardingPending;

  /// Whether the database holds the data of an import (ADR 0051).
  bool imported = false;

  /// What the `wipe-pending` marker holds, if it exists (ADR 0043).
  FakeWipeMarker wipeMarker;

  /// Whether [wipeMarker] authorizes a wipe.
  bool get wipePending => wipeMarker == FakeWipeMarker.pending;
  set wipePending(bool pending) =>
      wipeMarker = pending ? FakeWipeMarker.pending : FakeWipeMarker.absent;

  /// Whether the marker exists but was retired.
  bool get wipeRetired => wipeMarker == FakeWipeMarker.retired;

  /// What the marker held when it was last unlinked.
  FakeWipeMarker _unlinked = FakeWipeMarker.absent;

  /// Unlinks the marker. The unlink is not durable: [losePower] undoes it.
  void unlinkWipeMarker() {
    if (wipeMarker == FakeWipeMarker.absent) return;
    _unlinked = wipeMarker;
    wipeMarker = FakeWipeMarker.absent;
  }

  /// A power loss that undoes the last unlink of the marker, which comes
  /// back with the content it had on disk.
  void losePower() {
    if (wipeMarker == FakeWipeMarker.absent) wipeMarker = _unlinked;
  }

  /// Whether the last delete of a key by a wipe can still be lost: on
  /// Android it is written to disk asynchronously (ADR 0043).
  bool _keyDeleteUnflushed = false;

  /// A kill or a power loss before the last key delete of a wipe reached the
  /// disk: the old key is stored again. Returns whether there was one.
  bool loseKeyDelete() {
    if (!_keyDeleteUnflushed || hasKey) return false;
    _keyDeleteUnflushed = false;
    return hasKey = true;
  }

  /// Whether private files other than the database exist: downloaded
  /// datasets, temporary and cache files.
  bool privateFiles;

  /// Whether the file of the iOS widgets may be left, out of reach for good
  /// (ADR 0057).
  WidgetRemains widgetRemains = WidgetRemains.none;

  /// Whether the user chose another icon than the main one (ADR 0059).
  bool alternateIcon = false;

  /// Whether a completed wipe is noted, as on Android, which closes the app
  /// after a change of its icon (ADR 0059).
  bool wipeNoted = false;

  /// Whether the key store reports a delete as done but keeps the key.
  bool keyKeptOnDelete;

  /// Whether a key was deleted while the current wipe marker existed.
  bool keyDeletedByWipe = false;

  /// How many times a stored value was deleted by a wipe.
  int keyDeletes = 0;

  /// Whether the tabs were opened, after which the user may have written
  /// journal data; set by the tests when a launch ends ready and done.
  bool tabsOpened = false;

  /// How many unfinished databases were deleted.
  int databaseDiscards = 0;

  /// How many keys were stored.
  int keyWrites = 0;

  /// How many malformed values were deleted.
  int keyDiscards = 0;

  /// How many times the database was opened (or created).
  int databaseOpens = 0;
}

/// The wipe marker file of a [FakeDevice] (ADR 0043).
enum FakeWipeMarker { absent, pending, retired }

/// The operations of [InitializationPorts], to inject faults by name.
enum PortOp {
  storedKeyState,
  databaseExists,
  isOnboardingPending,
  discardUnfinishedDatabase,
  discardMalformedKey,
  createKey,
  verifyStoredKey,
  excludeFromBackup,
  markOnboardingPending,
  openDatabase,
  loadBundledDataset,
  recordDatasetState,
  isOnboardingDone,
  markOnboardingDone,
  importRows,
  commitImport,
  clearOnboardingPending,
  closeDatabase,
  isDatabaseUnreadable,
  isWipePending,
  markWipePending,
  deleteKey,
  deletePrivateFiles,
  resetAppIcon,
  clearWipeMarkers,
  abandonWipe,
  discardRetiredMarker,
  oldWidgetRemains,
  wasWipeCompleted,
  forgetCompletedWipe,
}

/// The app process dying right after an operation took effect. An [Error],
/// so the machine does not catch it, as it could not catch a killed process.
final class SimulatedCrash extends Error {
  /// Creates the crash after [op].
  new(this.op);

  /// The operation that completed just before the crash.
  final PortOp op;

  @override
  String toString() => 'SimulatedCrash(after ${op.name})';
}

/// [InitializationPorts] over a [FakeDevice], with injectable failures,
/// crashes and pauses.
///
/// It also enforces the invariants of ADR 0013 and ADR 0015 and throws
/// [StateError] when the machine breaks one: a key created over a stored key
/// or over an existing database, a valid key deleted, a malformed key
/// deleted while a database exists, a database deleted that has a key, no
/// marker or opened tabs, a marker written outside the excluded directory or
/// next to an existing database, a database created without the marker, the
/// marker removed before the setting, a database opened without a valid key
/// or before the backup
/// exclusion, a dataset recorded without an open database, onboarding
/// marked before the dataset was recorded.
///
/// For the wipe (ADR 0043) it also throws when: the wipe marker is written
/// with the database open; a key is deleted without the marker; a file is
/// deleted while a key is stored, the database is open or without the
/// marker; the markers are removed while a key, the database or another
/// private file is left; a wipe is abandoned after its key was deleted; a
/// key is created, a database opened or the onboarding marker written while
/// the wipe marker exists.
final class FakeInitializationPorts implements InitializationPorts {
  /// Creates the ports of one run of the app on [device].
  new(
    this.device, {
    Map<PortOp, InitializationFailure>? failures,
    Map<PortOp, InitializationFailure>? failuresAfter,
    this.crashAfter,
    Map<PortOp, Future<void>>? pauses,
  }) : failures = failures ?? {},
       failuresAfter = failuresAfter ?? {},
       pauses = pauses ?? {};

  /// The device this run sees.
  final FakeDevice device;

  /// The failure each operation throws, before taking effect. Can change
  /// between calls.
  final Map<PortOp, InitializationFailure> failures;

  /// The failure each operation throws after taking effect, as a platform
  /// call that reports an error after it did its work.
  final Map<PortOp, InitializationFailure> failuresAfter;

  /// The operation after which the process "dies".
  PortOp? crashAfter;

  /// A future each operation waits for before it runs.
  final Map<PortOp, Future<void>> pauses;

  /// Every operation called, in order.
  final List<PortOp> calls = [];

  bool _opened = false;
  bool _datasetLoaded = false;

  Future<void> _enter(PortOp op) async {
    calls.add(op);
    final pause = pauses[op];
    if (pause != null) await pause;
    final failure = failures[op];
    if (failure != null) throw failure;
  }

  void _leave(PortOp op) {
    if (crashAfter == op) throw SimulatedCrash(op);
    final failure = failuresAfter[op];
    if (failure != null) throw failure;
  }

  void _refuseWhileWiping(String what) {
    if (device.wipePending) throw StateError('$what while a wipe is pending');
  }

  @override
  Future<StoredKeyState> storedKeyState() async {
    await _enter(PortOp.storedKeyState);
    _leave(PortOp.storedKeyState);
    if (!device.hasKey) return StoredKeyState.absent;
    return device.keyMalformed
        ? StoredKeyState.malformed
        : StoredKeyState.valid;
  }

  @override
  Future<bool> isOnboardingPending() async {
    await _enter(PortOp.isOnboardingPending);
    _leave(PortOp.isOnboardingPending);
    return device.onboardingPending;
  }

  @override
  Future<void> markOnboardingPending() async {
    await _enter(PortOp.markOnboardingPending);
    _refuseWhileWiping('the onboarding marker written');
    if (device.hasDatabase) {
      throw StateError('a marker would make an existing database deletable');
    }
    if (!device.excluded) {
      throw StateError('the marker written before the backup exclusion');
    }
    device.onboardingPending = true;
    _leave(PortOp.markOnboardingPending);
  }

  @override
  Future<void> clearOnboardingPending() async {
    await _enter(PortOp.clearOnboardingPending);
    if (!device.onboardingDone) {
      throw StateError('the marker removed before the onboarding was done');
    }
    device.onboardingPending = false;
    _leave(PortOp.clearOnboardingPending);
  }

  @override
  Future<void> discardUnfinishedDatabase() async {
    await _enter(PortOp.discardUnfinishedDatabase);
    _refuseWhileWiping('an unfinished database discarded');
    if (device.hasKey) throw StateError('a database with a key deleted');
    if (!device.onboardingPending || !device.hasDatabase) {
      throw StateError('a database without the marker deleted');
    }
    if (device.tabsOpened) {
      throw StateError('a database that may hold journal data deleted');
    }
    device
      ..hasDatabase = false
      ..datasetRecorded = false
      ..onboardingDone = false
      ..imported = false
      ..onboardingPending = false
      ..databaseDiscards += 1;
    _leave(PortOp.discardUnfinishedDatabase);
  }

  @override
  Future<void> discardMalformedKey() async {
    await _enter(PortOp.discardMalformedKey);
    _refuseWhileWiping('a malformed key discarded');
    if (!device.hasKey || !device.keyMalformed) {
      throw StateError('a valid key, or no key, would be deleted');
    }
    if (device.hasDatabase) {
      throw StateError('a key would be deleted while a database exists');
    }
    device
      ..hasKey = false
      ..keyMalformed = false
      ..keyDiscards += 1;
    _leave(PortOp.discardMalformedKey);
  }

  @override
  Future<bool> databaseExists() async {
    await _enter(PortOp.databaseExists);
    _leave(PortOp.databaseExists);
    return device.hasDatabase;
  }

  @override
  Future<void> createKey() async {
    await _enter(PortOp.createKey);
    _refuseWhileWiping('a key created');
    if (device.hasKey) throw StateError('a stored key would be replaced');
    if (device.hasDatabase) {
      throw StateError('a new key would be created over an existing database');
    }
    device
      ..hasKey = true
      ..keyWrites += 1;
    _leave(PortOp.createKey);
  }

  @override
  Future<void> verifyStoredKey() async {
    await _enter(PortOp.verifyStoredKey);
    if (!device.hasKey || device.keyMalformed) {
      throw StateError('no valid key to verify');
    }
    _leave(PortOp.verifyStoredKey);
  }

  @override
  Future<void> excludeFromBackup() async {
    await _enter(PortOp.excludeFromBackup);
    device.excluded = true;
    _leave(PortOp.excludeFromBackup);
  }

  @override
  Future<WidgetRemains> oldWidgetRemains() async {
    await _enter(PortOp.oldWidgetRemains);
    if (device.wipePending) throw StateError('asked while a wipe is pending');
    _leave(PortOp.oldWidgetRemains);
    return device.widgetRemains;
  }

  @override
  Future<bool> wasWipeCompleted() async {
    await _enter(PortOp.wasWipeCompleted);
    if (device.wipePending) throw StateError('asked while a wipe is pending');
    if (device.onboardingDone) throw StateError('told next to a journal');
    _leave(PortOp.wasWipeCompleted);
    return device.wipeNoted;
  }

  @override
  Future<void> forgetCompletedWipe() async {
    await _enter(PortOp.forgetCompletedWipe);
    device.wipeNoted = false;
    _leave(PortOp.forgetCompletedWipe);
  }

  @override
  Future<bool> resetAppIcon() async {
    await _enter(PortOp.resetAppIcon);
    if (!device.wipePending || device.hasKey || device.hasDatabase) {
      throw StateError('the icon changed before the files were deleted');
    }
    if (device.alternateIcon) device.wipeNoted = true;
    device.alternateIcon = false;
    _leave(PortOp.resetAppIcon);
    return true;
  }

  @override
  Future<void> openDatabase() async {
    await _enter(PortOp.openDatabase);
    _refuseWhileWiping('the database opened');
    if (!device.hasKey || device.keyMalformed) {
      throw StateError('the database opened without a valid key');
    }
    if (!device.excluded) {
      throw StateError('the database opened before the backup exclusion');
    }
    if (!device.hasDatabase && !device.onboardingPending) {
      throw StateError('the database created without the marker');
    }
    if (device.databaseUnreadable) throw const DatabaseUnreadable('damaged');
    device
      ..hasDatabase = true
      ..databaseOpens += 1;
    _opened = true;
    _leave(PortOp.openDatabase);
  }

  @override
  Future<void> loadBundledDataset() async {
    await _enter(PortOp.loadBundledDataset);
    _datasetLoaded = true;
    _leave(PortOp.loadBundledDataset);
  }

  @override
  Future<void> recordDatasetState() async {
    await _enter(PortOp.recordDatasetState);
    if (!_opened || !_datasetLoaded) {
      throw StateError('dataset_state written before its prerequisites');
    }
    device.datasetRecorded = true;
    _leave(PortOp.recordDatasetState);
  }

  @override
  Future<bool> isOnboardingDone() async {
    await _enter(PortOp.isOnboardingDone);
    if (!_opened) throw StateError('setting read without an open database');
    _leave(PortOp.isOnboardingDone);
    return device.onboardingDone;
  }

  @override
  Future<void> markOnboardingDone() async {
    await _enter(PortOp.markOnboardingDone);
    if (!device.datasetRecorded) {
      throw StateError('onboarding marked before the dataset was recorded');
    }
    device.onboardingDone = true;
    _leave(PortOp.markOnboardingDone);
  }

  /// The transaction of an onboarding import (ADR 0051): the rows, then
  /// [markDone], then the commit. Whatever stops it before the commit, a crash
  /// too, takes both back. With [journalChanged] it writes nothing.
  Future<bool> importJournal(
    Future<void> Function() markDone, {
    bool journalChanged = false,
  }) async {
    if (!_opened) throw StateError('an import without an open database');
    if (journalChanged) return false;
    final (imported, done) = (device.imported, device.onboardingDone);
    try {
      await _enter(PortOp.importRows);
      device.imported = true;
      _leave(PortOp.importRows);
      await markDone();
      await _enter(PortOp.commitImport);
    } on Object {
      device
        ..imported = imported
        ..onboardingDone = done;
      rethrow;
    }
    _leave(PortOp.commitImport);
    return true;
  }

  @override
  Future<void> closeDatabase() async {
    await _enter(PortOp.closeDatabase);
    _opened = false;
    _datasetLoaded = false;
    _leave(PortOp.closeDatabase);
  }

  @override
  Future<bool> isDatabaseUnreadable() async {
    await _enter(PortOp.isDatabaseUnreadable);
    if (_opened) throw StateError('the file checked with the database open');
    if (!device.hasKey || device.keyMalformed) {
      throw StateError('the file checked without a valid key');
    }
    _leave(PortOp.isDatabaseUnreadable);
    return device.databaseUnreadable && device.unreadableConfirmed;
  }

  @override
  Future<bool> isWipePending() async {
    await _enter(PortOp.isWipePending);
    _leave(PortOp.isWipePending);
    return device.wipePending;
  }

  @override
  Future<void> markWipePending() async {
    await _enter(PortOp.markWipePending);
    if (_opened) throw StateError('the wipe marker written, database open');
    device
      ..wipeNoted = false
      ..wipePending = true;
    _leave(PortOp.markWipePending);
  }

  @override
  Future<void> deleteKey() async {
    await _enter(PortOp.deleteKey);
    if (!device.wipePending) {
      throw StateError('a key deleted without the wipe marker');
    }
    if (!device.keyKeptOnDelete) {
      if (device.hasKey) {
        device
          ..keyDeletedByWipe = true
          .._keyDeleteUnflushed = true;
      }
      device
        ..hasKey = false
        ..keyMalformed = false;
    }
    device.keyDeletes += 1;
    _leave(PortOp.deleteKey);
  }

  @override
  Future<WidgetRemains> deletePrivateFiles() async {
    await _enter(PortOp.deletePrivateFiles);
    if (device.hasKey) throw StateError('files deleted while a key is stored');
    if (_opened) throw StateError('files deleted while the database is open');
    if (!device.wipePending) {
      throw StateError('files deleted without the wipe marker');
    }
    device
      ..hasDatabase = false
      ..databaseUnreadable = false
      ..privateFiles = false
      ..excluded = false
      ..datasetRecorded = false
      ..onboardingDone = false
      ..imported = false
      ..tabsOpened = false;
    _leave(PortOp.deletePrivateFiles);
    return device.widgetRemains;
  }

  @override
  Future<void> clearWipeMarkers() async {
    await _enter(PortOp.clearWipeMarkers);
    if (device.hasKey || device.hasDatabase || device.privateFiles) {
      throw StateError('the wipe markers removed before everything else');
    }
    device
      ..onboardingPending = false
      ..wipeMarker = FakeWipeMarker.retired
      ..unlinkWipeMarker()
      ..keyDeletedByWipe = false;
    _leave(PortOp.clearWipeMarkers);
  }

  @override
  Future<void> abandonWipe() async {
    await _enter(PortOp.abandonWipe);
    if (device.keyDeletedByWipe) {
      throw StateError('a wipe abandoned after its key was deleted');
    }
    if (device.wipePending) device.wipeMarker = FakeWipeMarker.retired;
    device.unlinkWipeMarker();
    _leave(PortOp.abandonWipe);
  }

  @override
  Future<void> discardRetiredMarker() async {
    await _enter(PortOp.discardRetiredMarker);
    if (device.wipePending) throw StateError('a pending wipe forgotten');
    device.unlinkWipeMarker();
    _leave(PortOp.discardRetiredMarker);
  }
}
