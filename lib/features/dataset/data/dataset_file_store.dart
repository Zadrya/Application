// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';
import 'dart:math';

import 'package:zadrya/features/dataset/domain/release_verifier.dart';

/// The downloaded dataset on disk: one directory per release under [root],
/// named by the SHA-256 of its `substances.json`, holding the three files of
/// the release as they were downloaded (docs/SPEC.md, "Local data model":
/// the downloaded dataset lives in the app support directory with its
/// signature).
///
/// Writes are atomic: the three files go into a temporary sibling directory,
/// are flushed, and the directory is renamed into place in one step, so a
/// crash leaves either no release or a complete one, never part of one. A
/// stored release is not trusted for that: it is verified again at every
/// start (docs/adr/0011-dataset-loading.md).
final class DatasetFileStore {
  /// Creates the store over [root], which is created when first written.
  new(this.root, {Random? random}) : _random = random ?? Random.secure();

  /// The directory that holds the releases.
  final Directory root;

  final Random _random;

  /// File name of the dataset.
  static const substancesName = 'substances.json';

  /// File name of the signature.
  static const signatureName = 'substances.json.sig';

  /// File name of the manifest.
  static const manifestName = 'manifest.json';

  static final _sha256 = RegExp(r'^[0-9a-f]{64}$');

  Directory _release(String sha256) {
    // The name comes from the database: refuse anything but a hash, so it
    // can never point outside the root.
    if (!_sha256.hasMatch(sha256)) {
      throw ArgumentError.value(sha256, 'sha256', 'not a SHA-256');
    }
    return Directory('${root.path}/$sha256');
  }

  /// Stores [files] under [sha256], replacing a release with that hash.
  Future<void> write(String sha256, ReleaseFiles files) async {
    final target = _release(sha256);
    await root.create(recursive: true);
    final temporary = Directory('${target.path}.tmp-${_suffix()}');
    try {
      await temporary.create();
      for (final (name, bytes) in [
        (substancesName, files.substances),
        (signatureName, files.signature),
        (manifestName, files.manifest),
      ]) {
        await File('${temporary.path}/$name').writeAsBytes(bytes, flush: true);
      }
      if (target.existsSync()) {
        final previous = Directory('${target.path}.old-${_suffix()}');
        await target.rename(previous.path);
        await temporary.rename(target.path);
        await previous.delete(recursive: true);
      } else {
        await temporary.rename(target.path);
      }
    } finally {
      if (temporary.existsSync()) await temporary.delete(recursive: true);
    }
  }

  /// The release stored under [sha256], or null when it is missing or
  /// incomplete.
  Future<ReleaseFiles?> read(String sha256) async {
    final directory = _release(sha256);
    try {
      return ReleaseFiles(
        substances: await File('${directory.path}/$substancesName')
            .readAsBytes(),
        signature: await File('${directory.path}/$signatureName').readAsBytes(),
        manifest: await File('${directory.path}/$manifestName').readAsBytes(),
      );
    } on FileSystemException {
      return null;
    }
  }

  /// Deletes every release and leftover temporary directory except the
  /// release under [keep], if any.
  Future<void> deleteAllExcept(String? keep) async {
    if (!root.existsSync()) return;
    final kept = keep == null ? null : _release(keep).path;
    await for (final entry in root.list(followLinks: false)) {
      if (entry.path == kept) continue;
      await entry.delete(recursive: true);
    }
  }

  String _suffix() =>
      List.generate(8, (_) => _random.nextInt(16).toRadixString(16)).join();
}
