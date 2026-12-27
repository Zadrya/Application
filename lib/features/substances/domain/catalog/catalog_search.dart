// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'package:meta/meta.dart';
import 'package:zadrya/features/dataset/domain/models/substance_dataset.dart';

/// How a query matches.
enum MatchKind {
  /// It is the whole name or alias.
  exact,

  /// It is a part of it, or empty.
  part,

  /// It is only a typo away.
  typo,
}

/// One substance found by [CatalogSearch.search].
@immutable
final class CatalogMatch {
  /// Creates the match.
  const new({required this.substance, required this.kind, this.matchedAlias});

  /// The substance.
  final Substance substance;

  /// How well the query matches it.
  final MatchKind kind;

  /// The alias the query matched best, so the list can say why the
  /// substance is there; null when the name matched or the query is empty.
  final String? matchedAlias;
}

/// The catalog search of the Substances tab: accent- and typo-tolerant,
/// over names and aliases, with a psychoactive class filter (docs/SPEC.md,
/// Substances; docs/adr/0025-catalog-search-and-substance-screens.md).
///
/// Build once per dataset; [search] only reads the prepared texts.
@immutable
final class CatalogSearch {
  /// Prepares [substances] for searching.
  new(List<Substance> substances)
    : _entries = List.unmodifiable([
        for (final s in substances) _Entry(s, s.name, s.aliases),
      ]),
      classes = List.unmodifiable(
        {for (final s in substances) ...s.classes.psychoactive}.toList()
          ..sort(),
      );

  final List<_Entry<Substance>> _entries;

  /// The psychoactive classes the catalog uses, sorted, for the filter.
  final List<String> classes;

  /// The substances that match [query], best first, among those that list
  /// [psychoactiveClass] when it is given.
  ///
  /// A query that folds to nothing gives every substance (of the class),
  /// ordered by folded name: the whole catalog is always reachable.
  List<CatalogMatch> search(String query, {String? psychoactiveClass}) {
    final candidates = psychoactiveClass == null
        ? _entries
        : _entries.where(
            (e) => e.item.classes.psychoactive.contains(psychoactiveClass),
          );
    return List.unmodifiable([
      for (final (rank, entry) in _ranked(query, candidates))
        CatalogMatch(
          substance: entry.item,
          kind: rank.kind,
          matchedAlias: rank.textIndex == 0
              ? null
              : entry.item.aliases[rank.textIndex - 1],
        ),
    ]);
  }
}

/// What a search finds in the catalog and among the substances the user
/// named, in the order it is shown: [exactCatalog], [exactOwn], [own],
/// [catalog] (docs/adr/0027-logging-an-ingestion.md, Substance picker).
/// Nothing is in two of them.
@immutable
final class SubstanceMatches<T> {
  const new _({
    required this.exactCatalog,
    required this.exactOwn,
    required this.own,
    required this.catalog,
    required this.hidesTypos,
  });

  /// The catalog substances whose name or alias is the query. They come
  /// before [exactOwn]: they have the data.
  final List<CatalogMatch> exactCatalog;

  /// The user's own whose name is the query.
  final List<T> exactOwn;

  /// The user's other ones, without those only a typo away while
  /// [hidesTypos].
  final List<T> own;

  /// The other catalog substances; the ones only a typo away are last.
  final List<CatalogMatch> catalog;

  /// Whether something matches better than with a typo. A substance only a
  /// typo away then never stands above the catalog, as a recent one either:
  /// a full "MDMA" must not list MDA first.
  final bool hidesTypos;

  /// Whether nothing was found.
  bool get isEmpty =>
      exactCatalog.isEmpty &&
      exactOwn.isEmpty &&
      own.isEmpty &&
      catalog.isEmpty;
}

/// Searches [catalog] and [own], whose names are given by [nameOf], with the
/// same tolerance and order: what the user named themselves is found like the
/// catalog.
SubstanceMatches<T> searchSubstances<T>(
  String query, {
  required CatalogSearch catalog,
  required Iterable<T> own,
  required String Function(T item) nameOf,
  String? psychoactiveClass,
}) {
  final found = catalog.search(query, psychoactiveClass: psychoactiveClass);
  final named = _ranked(query, [
    for (final item in own) _Entry(item, nameOf(item)),
  ]);
  final hidesTypos =
      found.any((m) => m.kind != MatchKind.typo) ||
      named.any((m) => m.$1.kind != MatchKind.typo);
  return SubstanceMatches._(
    exactCatalog: List.unmodifiable(
      found.where((m) => m.kind == MatchKind.exact),
    ),
    exactOwn: List.unmodifiable([
      for (final (rank, entry) in named)
        if (rank.kind == MatchKind.exact) entry.item,
    ]),
    own: List.unmodifiable([
      for (final (rank, entry) in named)
        if (rank.kind == MatchKind.part ||
            rank.kind == MatchKind.typo && !hidesTypos)
          entry.item,
    ]),
    catalog: List.unmodifiable(found.where((m) => m.kind != MatchKind.exact)),
    hidesTypos: hidesTypos,
  );
}

/// The [candidates] that match [query], best first, then by folded name; all
/// of them, by folded name, when the query folds to nothing.
List<(_Rank, _Entry<T>)> _ranked<T>(
  String query,
  Iterable<_Entry<T>> candidates,
) {
  final q = foldForSearch(query);
  return [
    for (final entry in candidates)
      if (q.isEmpty ? const _Rank(1, 0, 0) : entry.rank(q) case final rank?)
        (rank, entry),
  ]..sort((a, b) {
    final byRank = a.$1.compareTo(b.$1);
    return byRank != 0 ? byRank : a.$2.compareByName(b.$2);
  });
}

/// The most edits a query of [length] folded characters may be from a
/// text: none under 4, one from 4 to 7, two from 8.
int maxTypos(int length) => length < 4
    ? 0
    : length < 8
    ? 1
    : 2;

/// [text] folded for comparison: lowercase, accents and the dataset's Greek
/// letters turned to Latin, and only letters and digits kept.
String foldForSearch(String text) => _words(text).join();

/// The words of [text], each folded; separators are dropped.
List<String> _words(String text) {
  final buffer = StringBuffer();
  for (final rune in text.toLowerCase().runes) {
    final char = String.fromCharCode(rune);
    buffer.write(_fold[char] ?? char);
  }
  return [
    for (final word in buffer.toString().split(_separator))
      if (word.replaceAll(_mark, '') case final w when w.isNotEmpty) w,
  ];
}

/// Anything that is not a letter, a digit or a combining mark separates
/// words.
final RegExp _separator = RegExp(r'[^\p{L}\p{N}\p{M}]+', unicode: true);

/// Combining marks: an accent typed as its own character.
final RegExp _mark = RegExp(r'\p{M}', unicode: true);

/// Precomposed Latin letters with their base letters, and the Greek letters
/// the dataset writes in names (ΑMT, βk-2C-B, α-PVP) with the Latin letters
/// users type for them. Lowercase only: the text is lowercased first.
final Map<String, String> _fold = {
  for (final (letters, base) in const [
    ('àáâãäåāăą', 'a'),
    ('çćĉċč', 'c'),
    ('ďđ', 'd'),
    ('èéêëēĕėęě', 'e'),
    ('ĝğġģ', 'g'),
    ('ĥħ', 'h'),
    ('ìíîïĩīĭįı', 'i'),
    ('ĵ', 'j'),
    ('ķ', 'k'),
    ('ĺļľŀł', 'l'),
    ('ñńņňŉ', 'n'),
    ('òóôõöøōŏő', 'o'),
    ('ŕŗř', 'r'),
    ('śŝşš', 's'),
    ('ţťŧ', 't'),
    ('ùúûüũūŭůűų', 'u'),
    ('ŵ', 'w'),
    ('ýÿŷ', 'y'),
    ('źżž', 'z'),
    ('α', 'a'),
    ('β', 'b'),
    ('γ', 'g'),
    ('δ', 'd'),
    ('ε', 'e'),
    ('κ', 'k'),
    ('μµ', 'm'),
  ])
    for (final letter in letters.split('')) letter: base,
  'ß': 'ss',
  'æ': 'ae',
  'œ': 'oe',
};

/// How well a query matches a substance, lower is better.
@immutable
final class _Rank implements Comparable<_Rank> {
  const new(this.tier, this.distance, this.textIndex);

  /// 0 exact, 1 prefix, 2 prefix of a later word, 3 inside, 4 typo.
  final int tier;

  /// Edits, for a typo; zero otherwise.
  final int distance;

  /// 0 for the name, 1 + the alias's index for an alias.
  final int textIndex;

  MatchKind get kind => switch (tier) {
    0 => MatchKind.exact,
    4 => MatchKind.typo,
    _ => MatchKind.part,
  };

  @override
  int compareTo(_Rank other) {
    if (tier != other.tier) return tier - other.tier;
    if (distance != other.distance) return distance - other.distance;
    return math.min(textIndex, 1) - math.min(other.textIndex, 1);
  }
}

/// Something with a name, its folded name and aliases.
final class _Entry<T> {
  new(this.item, this.name, [List<String> aliases = const []])
    : sortKey = foldForSearch(name),
      _texts = [_Text(name), for (final alias in aliases) _Text(alias)];

  final T item;
  final String name;
  final String sortKey;
  final List<_Text> _texts;

  int compareByName(_Entry<T> other) {
    final byKey = sortKey.compareTo(other.sortKey);
    return byKey != 0 ? byKey : name.compareTo(other.name);
  }

  /// The best rank of the name and aliases for the folded query [q]; the
  /// earlier text wins a tie, so the name before an alias.
  _Rank? rank(String q) {
    _Rank? best;
    for (final (i, text) in _texts.indexed) {
      final match = text.match(q);
      if (match == null) continue;
      final rank = _Rank(match.$1, match.$2, i);
      if (best == null ||
          rank.tier < best.tier ||
          (rank.tier == best.tier && rank.distance < best.distance)) {
        best = rank;
      }
    }
    return best;
  }
}

/// A name or alias, folded, with the folded text from each word start.
final class _Text {
  new(String text) : suffixes = _suffixes(_words(text));

  /// The folded text from each word on; the first is the whole text.
  final List<String> suffixes;

  static List<String> _suffixes(List<String> words) => [
    for (var i = 0; i < words.length; i++) words.sublist(i).join(),
  ];

  /// The tier and distance of the folded query [q], or null.
  (int, int)? match(String q) {
    if (suffixes.isEmpty) return null;
    final whole = suffixes.first;
    if (whole == q) return (0, 0);
    if (whole.startsWith(q)) return (1, 0);
    if (suffixes.skip(1).any((s) => s.startsWith(q))) return (2, 0);
    if (whole.contains(q)) return (3, 0);
    final allowed = maxTypos(q.length);
    if (allowed == 0) return null;
    final distance = suffixes.map((s) => prefixDistance(q, s)).reduce(math.min);
    return distance <= allowed ? (4, distance) : null;
  }
}

/// The fewest edits (insertions, deletions, substitutions, and swaps of two
/// neighbouring characters, each one edit) that turn [query] into some
/// prefix of [text]: the optimal string alignment distance to the closest
/// prefix.
int prefixDistance(String query, String text) {
  final q = query.runes.toList();
  final t = text.runes.toList();
  final rows = [
    for (var i = 0; i <= q.length; i++)
      List<int>.generate(t.length + 1, (j) => i == 0 ? j : (j == 0 ? i : 0)),
  ];
  for (var i = 1; i <= q.length; i++) {
    for (var j = 1; j <= t.length; j++) {
      final cost = q[i - 1] == t[j - 1] ? 0 : 1;
      var best = math.min(
        math.min(rows[i - 1][j] + 1, rows[i][j - 1] + 1),
        rows[i - 1][j - 1] + cost,
      );
      if (i > 1 && j > 1 && q[i - 1] == t[j - 2] && q[i - 2] == t[j - 1]) {
        best = math.min(best, rows[i - 2][j - 2] + 1);
      }
      rows[i][j] = best;
    }
  }
  return rows[q.length].reduce(math.min);
}
