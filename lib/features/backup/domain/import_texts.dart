// SPDX-License-Identifier: GPL-3.0-or-later

/// How an import adds text to notes the device has, and finds it again at the
/// next import, whatever else the user wrote around it
/// (docs/adr/0041-import-merge-and-replace.md, Added text).
library;

/// Whether [notes] have the lines of [text], without the white space around
/// it, one after the other. True for a blank [text].
bool holdsText(String notes, String text) {
  final wanted = _withLineFeeds(text.trim());
  return wanted.isEmpty ||
      '\n${_withLineFeeds(notes)}\n'.contains('\n$wanted\n');
}

/// Whether [notes] have a line that is [title], alone or after a label and a
/// colon. The label is not compared: it is in the language of the import that
/// wrote it. True for a blank [title].
bool holdsTitle(String notes, String title) {
  final wanted = oneLine(title);
  return wanted.isEmpty ||
      _withLineFeeds(notes)
          .split('\n')
          .map(oneLine)
          .any((line) => line == wanted || line.endsWith(': $wanted'));
}

final _spaces = RegExp(r'\s+');

/// [text] on one line, with single spaces.
String oneLine(String text) => text.trim().replaceAll(_spaces, ' ');

String _withLineFeeds(String text) => text.replaceAll('\r\n', '\n');

/// Notes made of [parts], each after an empty line; blank ones are left out.
/// `holdsText` finds each part in them.
String joinNotes(Iterable<String> parts) => [
  for (final part in parts)
    if (part.trim().isNotEmpty) part.trim(),
].join('\n\n');
