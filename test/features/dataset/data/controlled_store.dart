// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:io';

import 'package:zadrya/features/dataset/data/dataset_file_store.dart';
import 'package:zadrya/features/dataset/domain/release_verifier.dart';

/// A real store whose steps a test can hold or fail, so that it chooses the
/// order in which concurrent operations interleave.
final class ControlledStore extends DatasetFileStore {
  /// Creates the store over [root].
  new(super.root);

  /// While set, every [read] waits for it before it touches a file.
  Completer<void>? holdRead;

  /// While set, every [write] waits for it once the files are written.
  Completer<void>? holdWrite;

  /// While set, every [write] waits for it before it touches a file.
  Completer<void>? holdBeforeWrite;

  /// Whether [deleteAllExcept] fails before it deletes anything.
  bool failCleanup = false;

  /// How many times [read] started.
  int reads = 0;

  /// How many times [write] started.
  int writesAsked = 0;

  /// How many times [write] wrote its files.
  int writes = 0;

  @override
  Future<ReleaseFiles?> read(String sha256) async {
    reads++;
    await holdRead?.future;
    return await super.read(sha256);
  }

  @override
  Future<void> write(String sha256, ReleaseFiles files) async {
    writesAsked++;
    await holdBeforeWrite?.future;
    await super.write(sha256, files);
    writes++;
    await holdWrite?.future;
  }

  @override
  Future<void> deleteAllExcept(String? keep) async {
    if (failCleanup) throw const FileSystemException('cannot delete');
    await super.deleteAllExcept(keep);
  }
}
