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
    this.onboardingDone = false,
    this.onboardingPending = false,
  });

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

  /// Whether the private directories are excluded from backups.
  bool excluded = false;

  /// Whether `dataset_state` holds the active dataset.
  bool datasetRecorded = false;

  /// Whether `setting` says the onboarding was completed.
  bool onboardingDone;

  /// Whether the marker of an unfinished onboarding exists (ADR 0015).
  bool onboardingPending;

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
  clearOnboardingPending,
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
final class FakeInitializationPorts implements InitializationPorts {
  /// Creates the ports of one run of the app on [device].
  new(
    this.device, {
    Map<PortOp, InitializationFailure>? failures,
    this.crashAfter,
    Map<PortOp, Future<void>>? pauses,
  }) : failures = failures ?? {},
       pauses = pauses ?? {};

  /// The device this run sees.
  final FakeDevice device;

  /// The failure each operation throws, before taking effect. Can change
  /// between calls.
  final Map<PortOp, InitializationFailure> failures;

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
      ..onboardingPending = false
      ..databaseDiscards += 1;
    _leave(PortOp.discardUnfinishedDatabase);
  }

  @override
  Future<void> discardMalformedKey() async {
    await _enter(PortOp.discardMalformedKey);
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
  Future<void> openDatabase() async {
    await _enter(PortOp.openDatabase);
    if (!device.hasKey || device.keyMalformed) {
      throw StateError('the database opened without a valid key');
    }
    if (!device.excluded) {
      throw StateError('the database opened before the backup exclusion');
    }
    if (!device.hasDatabase && !device.onboardingPending) {
      throw StateError('the database created without the marker');
    }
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
}
