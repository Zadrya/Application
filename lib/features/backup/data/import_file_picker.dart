// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:zadrya/core/platform/scratch_files.dart';
import 'package:zadrya/features/backup/data/import_reader.dart';

/// No file could be picked. It carries no text of the platform error, which
/// can hold the file's name.
final class ImportPickException implements Exception {
  /// Creates the failure.
  const new({this.isBusy = false});

  /// Whether the system still copies the file of an earlier pick, as after a
  /// cancel: a pick works again once that copy ends.
  final bool isBusy;

  @override
  String toString() => 'ImportPickException(${isBusy ? 'busy' : ''})';
}

/// The copy the system made of the picked file.
final class PickedImport {
  /// A copy read through [file].
  const new(this.file, {required this.delete});

  /// Its size and content.
  final ImportFile file;

  /// Deletes this copy, with the directory the system made for it, and no
  /// other. It never throws, and may be called again.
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

  /// What file_picker answers while an earlier pick is not over (Android, then
  /// iOS).
  static const _busyCodes = {'already_active', 'multiple_request'};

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
    } on PlatformException catch (error) {
      throw ImportPickException(isBusy: _busyCodes.contains(error.code));
    } on Object {
      // Errors too: file_picker throws an ArgumentError for an answer it
      // cannot read.
      throw const ImportPickException();
    }
    if (picked == null) return null;
    final path = picked.path;
    if (path == null) throw const ImportPickException();
    final own = await _directoryOf(File(path));
    return PickedImport(
      ImportFile.atPath(path),
      delete: () async {
        if (own != null) await deleteQuietly(own);
      },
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

  /// The directory file_picker made for [copy] alone: the entry of one of
  /// [pickerDirectoryNames], directly inside a temporary directory, that holds
  /// it, however deep the provider's file name puts it.
  ///
  /// Null for a file anywhere else, which is no copy and is never deleted: the
  /// name of a directory says nothing, since the user's own can have the same.
  /// Links are resolved, because iOS gives one directory as `/var` and as
  /// `/private/var`.
  Future<Directory?> _directoryOf(File copy) async {
    final String path;
    final List<Directory> roots;
    try {
      path = await copy.resolveSymbolicLinks();
      roots = await _roots();
    } on Object {
      // It cannot be told, so nothing is deleted here: [deleteCopies] is the
      // second way.
      return null;
    }
    for (final root in roots) {
      final String base;
      try {
        base = await root.resolveSymbolicLinks();
      } on Object {
        // Missing or unreadable: the copy may still be in another one.
        continue;
      }
      for (final name in pickerDirectoryNames) {
        final parent = '$base/$name/';
        if (!path.startsWith(parent)) continue;
        return Directory(
          '$parent${path.substring(parent.length).split('/').first}',
        );
      }
    }
    return null;
  }
}
