// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// The directory for the one export staging file (ADR 0044), directly inside
/// the temporary directory. Every writer, the start-up sweep and the wipe
/// use this name, through [exportStagingDirectory].
const exportStagingDirectoryName = 'export-staging';

/// The export staging directory inside [temporary]. Creates nothing.
Directory exportStagingDirectory(Directory temporary) =>
    Directory('${temporary.path}/$exportStagingDirectoryName');

/// Where share_plus copies a shared file on Android before another app reads
/// it, inside the temporary directory (ADR 0044).
const sharePluginDirectoryName = 'share_plus';

/// The entries of the temporary and cache directories that can hold a copy of
/// the journal: the export staging directory, the copy share_plus makes
/// (Android), and the copies file_picker makes (Android, then iOS). See ADR
/// 0044. A wipe is unfinished while one of them is left (ADR 0043).
const Set<String> journalCopyNames = {
  exportStagingDirectoryName,
  sharePluginDirectoryName,
  'file_picker',
  'flutter_file_picker',
};

/// Whether [entity], an entry of a temporary or cache directory, is one of
/// [journalCopyNames].
bool mayHoldJournalCopy(FileSystemEntity entity) =>
    journalCopyNames.contains(entity.path.split('/').last);

/// `getTemporaryDirectory` (Android `cacheDir`, iOS `Library/Caches`) and,
/// on iOS, `NSTemporaryDirectory`, where file_picker puts its copies.
Future<List<Directory>> temporaryDirectories() async => [
  await getTemporaryDirectory(),
  if (Platform.isIOS) Directory.systemTemp,
];

/// Deletes [name] in each of [roots] until a listing no longer shows it.
/// False when one still does after three attempts, or cannot be listed. It
/// asks the listing because `exists()` also answers false when it cannot
/// tell.
Future<bool> deleteForGood(List<Directory> roots, String name) async {
  var gone = true;
  for (final root in roots) {
    var left = true;
    for (var attempt = 0; left && attempt < 3; attempt++) {
      await deleteQuietly(Directory('${root.path}/$name'));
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

/// Deletes [directory] with all it holds, and never throws.
Future<void> deleteQuietly(Directory directory) async {
  try {
    await directory.delete(recursive: true);
  } on Object {
    // Absent, or busy: the next start sweeps again.
  }
}
