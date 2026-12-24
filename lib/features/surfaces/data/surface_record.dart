// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// What the app remembers about the file its widgets read
/// (docs/adr/0057-ios-widget-extension.md, "The record").
enum SurfaceRecordState {
  /// No file was written since the last confirmed delete.
  none,

  /// A file may exist.
  mayExist,

  /// A file may exist, and an attempt to delete it found no container.
  outOfReach,
}

/// A small file of the app's own that says that the file of the widgets may
/// exist, for when its container cannot be asked. It holds one of two fixed
/// words and nothing of the journal.
///
/// A write and a removal throw a [FileSystemException], or what [_location]
/// throws, when they did not work; [read] never throws.
final class SurfaceRecord {
  /// Creates the record at [_location].
  const new(this._location);

  /// The record of the app: next to the database, in the directory that every
  /// start creates and excludes from backups (ADR 0012) before the app can
  /// write anything.
  const new forApp() : this(_appLocation);

  /// Its name, in `database/`, where the wipe keeps it (ADR 0043).
  static const fileName = 'widget-file';

  static const _mayExist = 'may exist';
  static const _outOfReach = 'out of reach';

  final Future<File> Function() _location;

  static Future<File> _appLocation() async {
    final support = await getApplicationSupportDirectory();
    return File('${support.path}/database/$fileName');
  }

  /// What it says. Anything but the exact words, such as a write that a power
  /// loss cut short, or a record that cannot be read, is
  /// [SurfaceRecordState.mayExist].
  Future<SurfaceRecordState> read() async {
    try {
      final file = await _location();
      return String.fromCharCodes(file.readAsBytesSync()) == _outOfReach
          ? SurfaceRecordState.outOfReach
          : SurfaceRecordState.mayExist;
    } on PathNotFoundException {
      return SurfaceRecordState.none;
    } on Exception {
      return SurfaceRecordState.mayExist;
    }
  }

  /// Records that a file may exist. It never creates the directory: one that
  /// is missing was not excluded from backups either.
  Future<void> markMayExist() => _write(_mayExist);

  /// Records that a file may exist where this build finds no container.
  Future<void> markOutOfReach() => _write(_outOfReach);

  Future<void> _write(String content) async =>
      (await _location()).writeAsStringSync(content, flush: true);

  /// Removes the record.
  Future<void> remove() async {
    try {
      (await _location()).deleteSync();
    } on PathNotFoundException {
      // Already gone.
    }
  }
}
