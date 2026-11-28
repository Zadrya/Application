// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Why a directory could not be excluded from backups.
///
/// The iOS handler (`ios/Runner/BackupExclusion.swift`) sends the same names
/// as [PlatformException.code].
enum BackupExclusionFailure {
  /// The path is not absolute, or has a `.` or `..` component.
  invalidPath,

  /// The path is not Application Support or a directory inside it.
  outsideApplicationSupport,

  /// The directory, or one of its parents, could not be created, or a file
  /// that is not a directory is in the way.
  createFailed,

  /// Setting the exclusion flag failed.
  setFailed,

  /// Reading the exclusion flag back failed.
  readFailed,

  /// The flag reads back as not excluded after it was set.
  notExcluded,

  /// The platform failed in a way it does not classify.
  unexpected,

  /// The platform channel is missing or answered something unexpected.
  unavailable,
}

/// A directory could not be excluded from backups.
///
/// Callers must not go on writing private data into [path] after this: the
/// data would end up in a cloud backup (ADR 0012).
class BackupExclusionException implements Exception {
  /// Creates the error for [path].
  const new(this.failure, this.path, [this.details]);

  /// What went wrong.
  final BackupExclusionFailure failure;

  /// The directory the call was about.
  final String path;

  /// The platform's own description, for logs that stay on the device.
  final String? details;

  @override
  String toString() =>
      'BackupExclusionException(${failure.name}, $path'
      '${details == null ? '' : ', $details'})';
}

/// Keeps directories out of the platform's cloud backups (ADR 0012).
///
/// Call [ensureExcluded] when a private directory (the database, downloaded
/// datasets) is created, and again at every start: it is idempotent, and a
/// restore or an OS update could clear the flag. Any failure throws a
/// [BackupExclusionException]; it is never ignored.
abstract interface class BackupExclusion {
  /// The implementation for [platform] (default: the current one).
  ///
  /// iOS uses the platform channel; Android needs no call, because the
  /// manifest turns backups off for the whole app. Any other platform is not
  /// supported and throws [UnsupportedError].
  factory forPlatform([TargetPlatform? platform]) {
    return switch (platform ?? defaultTargetPlatform) {
      TargetPlatform.iOS => MethodChannelBackupExclusion(),
      TargetPlatform.android => const ManifestBackupExclusion(),
      final other => throw UnsupportedError(
        'backup exclusion is not implemented for $other',
      ),
    };
  }

  /// Creates [directory] if it is missing, excludes it from backups and
  /// checks that the exclusion reads back.
  Future<void> ensureExcluded(Directory directory);

  /// Whether [directory] is excluded from backups. Creates nothing.
  Future<bool> isExcluded(Directory directory);
}

/// The iOS implementation, over the `io.github.zadrya.app/backup` channel.
///
/// The Swift side only accepts Application Support or a directory inside it,
/// and sets `URLResourceValues.isExcludedFromBackup` on it.
class MethodChannelBackupExclusion implements BackupExclusion {
  /// Creates the implementation over [channel] (the app's channel by default).
  new([MethodChannel? channel])
    : _channel = channel ?? const MethodChannel(channelName);

  /// The name of the platform channel, shared with `ios/Runner/BackupExclusion.swift`.
  static const channelName = 'io.github.zadrya.app/backup';

  final MethodChannel _channel;

  @override
  Future<void> ensureExcluded(Directory directory) async {
    final excluded = await _call('ensureExcluded', directory);
    if (!excluded) {
      throw BackupExclusionException(
        BackupExclusionFailure.notExcluded,
        directory.path,
      );
    }
  }

  @override
  Future<bool> isExcluded(Directory directory) =>
      _call('isExcluded', directory);

  Future<bool> _call(String method, Directory directory) async {
    final path = directory.path;
    final Object? result;
    try {
      result = await _channel.invokeMethod<Object?>(method, {'path': path});
    } on PlatformException catch (error) {
      throw BackupExclusionException(
        _failureFor(error.code),
        path,
        error.message,
      );
    } on MissingPluginException catch (error) {
      throw BackupExclusionException(
        BackupExclusionFailure.unavailable,
        path,
        error.message,
      );
    }
    if (result is! bool) {
      throw BackupExclusionException(
        BackupExclusionFailure.unavailable,
        path,
        'unexpected result: $result',
      );
    }
    return result;
  }

  static BackupExclusionFailure _failureFor(String code) {
    for (final failure in BackupExclusionFailure.values) {
      if (failure.name == code) return failure;
    }
    return BackupExclusionFailure.unavailable;
  }
}

/// The Android implementation: `android:allowBackup="false"` and the data
/// extraction rules in the manifest already keep every file of the app out
/// of cloud backup and device transfer (`tool/check-backup.sh`).
///
/// [ensureExcluded] still creates the directory, so callers behave the same
/// on both platforms.
class ManifestBackupExclusion implements BackupExclusion {
  /// Creates the Android implementation.
  const new();

  @override
  Future<void> ensureExcluded(Directory directory) async {
    try {
      await directory.create(recursive: true);
    } on FileSystemException catch (error) {
      throw BackupExclusionException(
        BackupExclusionFailure.createFailed,
        directory.path,
        error.message,
      );
    }
  }

  @override
  Future<bool> isExcluded(Directory directory) async => true;
}

/// An in-memory [BackupExclusion] for tests: it records the directories it
/// excluded and can be told to fail.
@visibleForTesting
class FakeBackupExclusion implements BackupExclusion {
  /// The paths [ensureExcluded] succeeded for, in call order, with repeats.
  final List<String> calls = [];

  /// The paths that read back as excluded.
  final Set<String> excluded = {};

  /// When set, every call throws a [BackupExclusionException] with it.
  BackupExclusionFailure? failWith;

  @override
  Future<void> ensureExcluded(Directory directory) async {
    _maybeFail(directory);
    calls.add(directory.path);
    excluded.add(directory.path);
  }

  @override
  Future<bool> isExcluded(Directory directory) async {
    _maybeFail(directory);
    return excluded.contains(directory.path);
  }

  void _maybeFail(Directory directory) {
    final failure = failWith;
    if (failure != null) {
      throw BackupExclusionException(failure, directory.path);
    }
  }
}
