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

/// The one spelling of each person among [names], by [consumerKey]: the
/// cleaned spelling used most often, the smallest one on a tie, so it does
/// not depend on the order of [names]. Built in one pass; blank names (the
/// user) are left out.
Map<String, String> canonicalSpellings(Iterable<String?> names) {
  final counts = <String, Map<String, int>>{};
  for (final name in names) {
    final spelling = cleanConsumerName(name);
    if (spelling == null) continue;
    final ofPerson = counts[spelling.toLowerCase()] ??= {};
    ofPerson[spelling] = (ofPerson[spelling] ?? 0) + 1;
  }
  return {
    for (final MapEntry(:key, :value) in counts.entries) key: _mostUsed(value),
  };
}

/// The spelling with the highest count in [counts], the smallest on a tie.
String _mostUsed(Map<String, int> counts) {
  String? best;
  var bestCount = 0;
  for (final MapEntry(key: spelling, value: count) in counts.entries) {
    if (count > bestCount ||
        (count == bestCount && spelling.compareTo(best!) < 0)) {
      best = spelling;
      bestCount = count;
    }
  }
  return best!;
}

/// The one spelling of [input]'s person, given the [known] names already
/// stored: their spelling among the known names ([canonicalSpellings]), or
/// [input] cleaned when none is known; null for the user. The same person
/// always gets the same spelling, whatever the order of [known], so "alex "
/// joins "Alex" instead of making a second person.
String? normalizeConsumerName(String? input, Iterable<String?> known) {
  final cleaned = cleanConsumerName(input);
  if (cleaned == null) return null;
  return canonicalSpellings(known)[cleaned.toLowerCase()] ?? cleaned;
}

/// The companions among [stored] names: one canonical spelling
/// ([canonicalSpellings]) per person, blank names (the user) left out,
/// sorted.
List<String> companionsOf(Iterable<String?> stored) =>
    canonicalSpellings(stored).values.toList()..sort();
