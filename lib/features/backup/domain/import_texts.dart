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

String _withLineFeeds(String text) => text.replaceAll('\r\n', '\n');

/// Notes made of [parts], each after an empty line; blank ones are left out.
/// `holdsText` finds each part in them.
String joinNotes(Iterable<String> parts) => [
  for (final part in parts)
    if (part.trim().isNotEmpty) part.trim(),
].join('\n\n');
