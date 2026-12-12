// SPDX-License-Identifier: GPL-3.0-or-later

/// The one rule for who a consumer name means
/// (docs/adr/0038-consumer-names.md): logging, the interaction check, the
/// redose and tolerance estimates, the totals, the calendar and the stats all
/// compare and fold names with it, so a name typed today matches the rows
/// stored with an older spelling. Stored rows are never rewritten.
library;

final _spaces = RegExp(r'\s+');

/// [name] trimmed, with every run of white space made one space; null (the
/// user, "me") when nothing is left or [name] is null.
String? cleanConsumerName(String? name) {
  if (name == null) return null;
  final cleaned = name.trim().replaceAll(_spaces, ' ');
  return cleaned.isEmpty ? null : cleaned;
}

/// Who [name] means: [cleanConsumerName] in lower case, so names that differ
/// only in case or white space are one person; null for the user.
String? consumerKey(String? name) => cleanConsumerName(name)?.toLowerCase();

/// Whether [a] and [b] name the same consumer ([consumerKey]); a blank name
/// and null are both the user.
bool sameConsumer(String? a, String? b) => consumerKey(a) == consumerKey(b);

/// The one spelling of [input]'s person, given the [known] names already
/// stored: the smallest cleaned spelling among the known names of the same
/// person ([sameConsumer]), or [input] cleaned when none is known; null for
/// the user. The same person always gets the same spelling, whatever the
/// order of [known], so "alex " joins "Alex" instead of making a second
/// person.
String? normalizeConsumerName(String? input, Iterable<String?> known) {
  final cleaned = cleanConsumerName(input);
  if (cleaned == null) return null;
  final key = cleaned.toLowerCase();
  String? match;
  for (final stored in known) {
    final spelling = cleanConsumerName(stored);
    if (spelling == null || spelling.toLowerCase() != key) continue;
    if (match == null || spelling.compareTo(match) < 0) match = spelling;
  }
  return match ?? cleaned;
}

/// The companions among [stored] names: one canonical spelling
/// ([normalizeConsumerName]) per person, blank names (the user) left out,
/// sorted.
List<String> companionsOf(Iterable<String?> stored) {
  final names = [...stored];
  return {for (final name in names) ?normalizeConsumerName(name, names)}
      .toList()
    ..sort();
}
