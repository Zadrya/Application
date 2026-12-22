// SPDX-License-Identifier: GPL-3.0-or-later

/// How an import adds text to notes the device has, and finds it again at the
/// next import, whatever else the user wrote around it
/// (docs/adr/0041-import-merge-and-replace.md, Added text).
library;

/// Whether [notes] have the lines of [text], one after the other. White space
/// at the ends of the lines and around the text does not count, on either
/// side. True for a blank [text].
bool holdsText(String notes, String text) {
  final wanted = _trimmedLines(text).trim();
  return wanted.isEmpty ||
      '\n${_trimmedLines(notes)}\n'.contains('\n$wanted\n');
}

String _trimmedLines(String text) =>
    text.split('\n').map((line) => line.trim()).join('\n');

/// Whether [notes] have a line that is [title], alone or after a label and a
/// colon. The label is not compared: it is in the language of the import that
/// wrote it. True for a blank [title].
bool holdsTitle(String notes, String title) {
  final wanted = oneLine(title);
  return wanted.isEmpty ||
      notes
          .split('\n')
          .map(oneLine)
          .any((line) => line == wanted || line.endsWith(': $wanted'));
}

final _spaces = RegExp(r'\s+');

/// [text] on one line, with single spaces.
String oneLine(String text) => text.trim().replaceAll(_spaces, ' ');

/// [notes] with each of [added] after them, each after an empty line; blank
/// ones are left out. The user's own [notes] stay as they are, to the last
/// space, unless they are blank. `holdsText` finds each part in the result.
String addToNotes(String notes, Iterable<String> added) {
  final parts = [
    for (final part in added)
      if (part.trim().isNotEmpty) part.trim(),
  ];
  if (parts.isEmpty) return notes;
  return [if (notes.trim().isNotEmpty) notes, ...parts].join('\n\n');
}
