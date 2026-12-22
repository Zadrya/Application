// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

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
