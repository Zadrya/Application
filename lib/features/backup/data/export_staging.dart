// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';
import 'package:zadrya/core/platform/scratch_files.dart';

/// The staging file could not be written. It carries no path and no text of
/// the system error.
final class ExportStagingException implements Exception {
  /// Creates the failure.
  const new({required this.diskFull});

  /// Whether the device has no room left.
  final bool diskFull;

  @override
  String toString() => 'ExportStagingException(diskFull: $diskFull)';
}

/// An export file waiting for the share sheet, alone in its own directory.
final class StagedExport {
  /// The staged [file], whose parent directory is only its own.
  const new(this.file);

  /// The file to share.
  final File file;

  /// Deletes the file and its directory. It never throws: what it cannot
  /// delete, the sweep of the next start does.
  Future<void> delete() => _deleteQuietly(file.parent);
}

/// The temporary files of the export (ADR 0044): one staging file per
/// export, deleted after the share, and the sweep of every start.
final class ExportStaging {
  /// Staging under [roots], the app's temporary directories; new files go
  /// under the first.
  new({Future<List<Directory>> Function()? roots})
    : _roots = roots ?? _temporaryDirectories;

  final Future<List<Directory>> Function() _roots;
  Future<void>? _sweeping;

  /// Writes [bytes] as [name] in a new directory, so that no export can
  /// touch the file of another one. Throws an [ExportStagingException],
  /// leaving nothing behind, when it cannot.
  Future<StagedExport> stage(String name, Uint8List bytes) async {
    // A sweep still running would delete the new file too.
    await _sweeping;
    Directory? own;
    try {
      final root = (await _roots()).first;
      final staging = exportStagingDirectory(root);
      await staging.create(recursive: true);
      own = await staging.createTemp('export-');
      final file = File('${own.path}/$name');
      await file.writeAsBytes(bytes, flush: true);
      return StagedExport(file);
    } on Object catch (error) {
      if (own != null) await _deleteQuietly(own);
      throw ExportStagingException(
        diskFull: error is FileSystemException && _isDiskFull(error),
      );
    }
  }

  /// Deletes the share plugin's copy. Only when no share sheet opened: after
  /// a share, the chosen app may still be reading it.
  Future<void> deleteShareCopies() => _delete(const {sharePluginDirectoryName});

  /// Deletes every staging file and the share plugin's copies, whoever may
  /// still be reading them, and returns whether every staging file is gone.
  /// It never throws. No export may be writing its staging file meanwhile.
  ///
  /// The staging files go first: on Android share_plus copies them on a
  /// thread of its own, which nothing here can stop or await. It makes its
  /// directory, opens the staging file, then creates the copy. So without a
  /// staging file no copy can start, and one that had just started can only
  /// land in a directory that is still there, which is why the deletion is
  /// checked and tried again.
  Future<bool> clear() async {
    final List<Directory> roots;
    try {
      roots = await _roots();
    } on Object {
      return false;
    }
    final gone = await _deleteForGood(roots, exportStagingDirectoryName);
    await _deleteForGood(roots, sharePluginDirectoryName);
    return gone;
  }

  /// Deletes every staging file and every copy the plugins left
  /// ([journalCopyNames]), as each start does. It never throws.
  Future<void> sweep() =>
      _sweeping ??= _delete(journalCopyNames)
          .whenComplete(() => _sweeping = null);

  Future<void> _delete(Set<String> names) async {
    final List<Directory> roots;
    try {
      roots = await _roots();
    } on Object {
      return;
    }
    for (final root in roots) {
      for (final name in names) {
        await _deleteQuietly(Directory('${root.path}/$name'));
      }
    }
  }
}

/// `getTemporaryDirectory` (Android `cacheDir`, iOS `Library/Caches`) and,
/// on iOS, `NSTemporaryDirectory`, where file_picker puts its copies.
Future<List<Directory>> _temporaryDirectories() async => [
  await getTemporaryDirectory(),
  if (Platform.isIOS) Directory.systemTemp,
];

/// Deletes [name] in each of [roots] until a listing no longer shows it.
/// False when one still does after three attempts, or cannot be listed. It
/// asks the listing because `exists()` also answers false when it cannot
/// tell.
Future<bool> _deleteForGood(List<Directory> roots, String name) async {
  var gone = true;
  for (final root in roots) {
    var left = true;
    for (var attempt = 0; left && attempt < 3; attempt++) {
      await _deleteQuietly(Directory('${root.path}/$name'));
      left = await _isListed(root, name);
    }
    gone = gone && !left;
  }
  return gone;
}

Future<bool> _isListed(Directory root, String name) async {
  try {
    return await root
        .list(followLinks: false)
        .any((entry) => entry.path.split('/').last == name);
  } on PathNotFoundException {
    return false; // No temporary directory, so nothing in it.
  } on Object {
    return true;
  }
}

Future<void> _deleteQuietly(Directory directory) async {
  try {
    await directory.delete(recursive: true);
  } on Object {
    // Absent, or busy: the next start sweeps again.
  }
}

/// ENOSPC, or EDQUOT (Linux, then Darwin).
bool _isDiskFull(FileSystemException error) =>
    const {28, 122, 69}.contains(error.osError?.errorCode);
