// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:zadrya/core/platform/scratch_files.dart';
import 'package:zadrya/features/backup/data/import_file_picker.dart';
import 'package:zadrya/features/backup/data/import_reader.dart';

/// A picker whose user picks [file], which it copies for real under
/// [scratch], as file_picker does.
final class FakeImportFilePicker implements ImportFilePicker {
  /// Creates the picker over the temporary directory [scratch].
  new(this.scratch);

  /// The app's temporary directory.
  final Directory scratch;

  /// The content of the file the user picks; null when they pick none.
  List<int>? file;

  /// The size the copy says it has, if not its own.
  int? length;

  /// Thrown instead of an answer, once the copy is made.
  Object? failure;

  /// Awaited while the picker is open, while the copy is written and while it
  /// is read, if set.
  Future<void> Function()? whileOpen;

  /// See [whileOpen].
  Future<void> Function()? whileCopying;

  /// See [whileOpen].
  Future<void> Function()? whileReading;

  /// Whether a pick may start before the last one ended. The plugin refuses it
  /// on both systems while a copy is being written.
  bool allowsOverlap = false;

  /// Whether [deleteCopies] deletes nothing, as when a directory cannot be
  /// listed.
  bool failsToDeleteCopies = false;

  /// How many times [deleteCopies] was called.
  int cleanUps = 0;

  int _open = 0;

  /// How many times the picker was opened.
  int picks = 0;

  late final _system = SystemImportFilePicker(roots: () async => [scratch]);

  /// The files under the picker's directories.
  List<String> get copies => [
    for (final entity in scratch.listSync(recursive: true))
      if (entity is File &&
          pickerDirectoryNames.any(
            (name) => entity.path.startsWith('${scratch.path}/$name/'),
          ))
        entity.path.substring(scratch.path.length + 1),
  ];

  @override
  Future<PickedImport?> pick({void Function()? onCopying}) async {
    if (_open > 0 && !allowsOverlap) {
      throw const ImportPickException(isBusy: true);
    }
    _open++;
    try {
      return await _pick(onCopying);
    } finally {
      _open--;
    }
  }

  Future<PickedImport?> _pick(void Function()? onCopying) async {
    final pick = ++picks;
    final (file, length, failure) = (this.file, this.length, this.failure);
    final reading = whileReading;
    await whileOpen?.call();
    if (file == null && failure == null) return null;
    onCopying?.call();
    final copy = File('${scratch.path}/file_picker/$pick/journal')
      ..createSync(recursive: true)
      ..writeAsBytesSync(file ?? const [1]);
    await whileCopying?.call();
    if (failure != null) {
      Error.throwWithStackTrace(failure, StackTrace.current);
    }
    final real = ImportFile.atPath(copy.path);
    return PickedImport(
      ImportFile(
        length: () async => length ?? await real.length(),
        read: () async {
          await reading?.call();
          return await real.read();
        },
      ),
      delete: () => deleteQuietly(copy.parent),
    );
  }

  @override
  Future<bool> deleteCopies() async {
    cleanUps++;
    return !failsToDeleteCopies && await _system.deleteCopies();
  }
}
