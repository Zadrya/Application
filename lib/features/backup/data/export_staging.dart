// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

/// The directory of the staging files, under the temporary directory
/// (docs/adr/0044-export-and-import-files.md). The one place that names it.
const exportStagingDirectoryName = 'export';

/// Where share_plus copies a shared file on Android before another app reads
/// it, under the temporary directory (ADR 0044).
const sharePluginDirectoryName = 'share_plus';

/// Where file_picker copies a picked file, on Android and on iOS (ADR 0044).
const pickerDirectoryNames = ['file_picker', 'flutter_file_picker'];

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
      final staging = Directory('${root.path}/$exportStagingDirectoryName');
      await staging.create(recursive: true);
      own = await staging.createTemp('export-');
      final file = File('${own.path}/$name');
      await file.writeAsBytes(bytes, flush: true);
      return StagedExport(file);
    } on Exception catch (error) {
      if (own != null) await _deleteQuietly(own);
      throw ExportStagingException(
        diskFull: error is FileSystemException && _isDiskFull(error),
      );
    }
  }

  /// Deletes the share plugin's copy. Only when no share sheet opened: after
  /// a share, the chosen app may still be reading it.
  Future<void> deleteShareCopies() => _delete(const [sharePluginDirectoryName]);

  /// Deletes every staging file and every copy the plugins left, as each
  /// start does. It never throws.
  Future<void> sweep() => _sweeping ??= _delete(const [
    exportStagingDirectoryName,
    sharePluginDirectoryName,
    ...pickerDirectoryNames,
  ]).whenComplete(() => _sweeping = null);

  Future<void> _delete(List<String> names) async {
    final List<Directory> roots;
    try {
      roots = await _roots();
    } on Exception {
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

Future<void> _deleteQuietly(Directory directory) async {
  try {
    await directory.delete(recursive: true);
  } on FileSystemException {
    // Absent, or busy: the next start sweeps again.
  }
}

/// ENOSPC, or EDQUOT (Linux, then Darwin).
bool _isDiskFull(FileSystemException error) =>
    const {28, 122, 69}.contains(error.osError?.errorCode);
