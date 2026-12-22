// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:zadrya/core/platform/scratch_files.dart';
import 'package:zadrya/features/backup/data/import_reader.dart';

/// No file could be picked. It carries no text of the platform error, which
/// can hold the file's name.
final class ImportPickException implements Exception {
  /// Creates the failure.
  const new();

  @override
  String toString() => 'ImportPickException()';
}

/// The copy the system made of the picked file.
final class PickedImport {
  /// A copy read through [file].
  const new(this.file, {required this.delete});

  /// Its size and content.
  final ImportFile file;

  /// Deletes this copy and no other. It never throws, and may be called again.
  final Future<void> Function() delete;
}

/// The system's file picker, the only way a file enters the app
/// (docs/adr/0044-export-and-import-files.md).
abstract interface class ImportFilePicker {
  /// Lets the user pick one file of any type, and returns its copy, which the
  /// caller deletes; null when the user picked none. The app has no permission
  /// to read anything else.
  ///
  /// [onCopying] is called when the system starts to write the copy, if it
  /// says so. Throws an [ImportPickException].
  Future<PickedImport?> pick({void Function()? onCopying});

  /// Deletes every copy a pick left, whoever reads it, and returns whether
  /// they are all gone. It never throws.
  Future<bool> deleteCopies();
}

/// The picker through file_picker.
final class SystemImportFilePicker implements ImportFilePicker {
  /// Creates the picker, whose copies are under `roots`, the app's temporary
  /// directories.
  const new({this._roots = temporaryDirectories});

  final Future<List<Directory>> Function() _roots;

  @override
  Future<PickedImport?> pick({void Function()? onCopying}) async {
    final PlatformFile? picked;
    try {
      picked = await FilePicker.pickFile(
        onFileLoading: (status) {
          if (status == FilePickerStatus.picking) onCopying?.call();
        },
      );
    } on Object {
      // Errors too: file_picker throws an ArgumentError for an answer it
      // cannot read.
      throw const ImportPickException();
    }
    if (picked == null) return null;
    final path = picked.path;
    if (path == null) throw const ImportPickException();
    return PickedImport(
      ImportFile.atPath(path),
      delete: () => _deleteCopy(File(path)),
    );
  }

  @override
  Future<bool> deleteCopies() async {
    final List<Directory> roots;
    try {
      roots = await _roots();
    } on Object {
      return false;
    }
    var gone = true;
    for (final name in pickerDirectoryNames) {
      gone = await deleteForGood(roots, name) && gone;
    }
    return gone;
  }

  /// Deletes [copy] with the directory file_picker made for it alone. A file
  /// anywhere else is no copy, and is never touched.
  static Future<void> _deleteCopy(File copy) async {
    final own = copy.parent;
    if (pickerDirectoryNames.contains(own.parent.path.split('/').last)) {
      await deleteQuietly(own);
    }
  }
}
