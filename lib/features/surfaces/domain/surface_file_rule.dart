// SPDX-License-Identifier: GPL-3.0-or-later

/// When the file the widgets read is written, deleted or left
/// (docs/adr/0053-content-of-surfaces-outside-the-app.md, "Keeping the file up
/// to date").
library;

import 'package:meta/meta.dart';
import 'package:zadrya/features/surfaces/domain/surface_content.dart';

/// Whether the user has a widget on a screen that shows the content.
enum WidgetPresence {
  /// At least one.
  installed,

  /// None: there must be no file.
  none,

  /// The system did not say. It is never read as [none] or as [installed].
  unknown,
}

/// What the file holds, as far as this process knows.
@immutable
sealed class SurfaceFileState {
  const new();
}

/// An earlier process may have left one, or a call failed: it may hold
/// anything, a name included.
final class FileUnknown extends SurfaceFileState {
  /// Creates the state.
  const new();
}

/// There is no file.
final class NoFile extends SurfaceFileState {
  /// Creates the state.
  const new();
}

/// It holds [content].
final class FileHolds extends SurfaceFileState {
  /// Creates the state.
  const new(this.content);

  /// What was written last.
  final SurfaceContent content;
}

/// What to do with the file.
@immutable
sealed class SurfaceStep {
  const new();
}

/// Nothing.
final class KeepFile extends SurfaceStep {
  /// Creates the step.
  const new();
}

/// Delete it.
final class DeleteFile extends SurfaceStep {
  /// Creates the step.
  const new();
}

/// Replace it with [content].
final class WriteFile extends SurfaceStep {
  /// Creates the step.
  const new(this.content);

  /// What to write.
  final SurfaceContent content;
}

/// The step that brings the [file] up to date.
///
/// [namesVisible] is null until the setting that hides names has been read:
/// a [content] from before that is not a decision, and what is on show stays.
/// A [content] of null has not been read yet, which is never "nothing active".
///
/// Only a widget that is known to be installed is a reason to write. While
/// that is not known, a file that is known to be wrong, or that may hold a
/// name the user has hidden, is deleted: an empty widget says nothing.
SurfaceStep surfaceStepFor({
  required WidgetPresence presence,
  required bool? namesVisible,
  required SurfaceContent? content,
  required SurfaceFileState file,
}) {
  final held = file is FileHolds ? file.content : null;
  final isHidden = namesVisible == false;
  // A content with a name can only be older than the setting.
  final isStale = isHidden && content is ActiveWithNames;
  final next = namesVisible == null || isStale ? null : content;
  switch (presence) {
    case WidgetPresence.none:
      return file is NoFile ? const KeepFile() : const DeleteFile();
    case WidgetPresence.unknown:
      final mayTell =
          isHidden && (file is FileUnknown || held is ActiveWithNames);
      final isWrong = held != null && next != null && next != held;
      return mayTell || isWrong ? const DeleteFile() : const KeepFile();
    case WidgetPresence.installed:
      if (next != null) {
        return next == held ? const KeepFile() : WriteFile(next);
      }
      return isHidden && held is ActiveWithNames
          ? WriteFile(held.withoutNames)
          : const KeepFile();
  }
}
