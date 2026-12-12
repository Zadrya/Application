// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:meta/meta.dart';
import 'package:zadrya/features/journal/domain/models/checks.dart';
import 'package:zadrya/features/journal/domain/models/experience.dart';
import 'package:zadrya/features/journal/domain/models/ingestion.dart';
import 'package:zadrya/features/substances/domain/catalog/catalog_search.dart';

/// The order of the journal list (docs/SPEC.md, Journal: "newest first,
/// favorites pinned on top"): favorites first, then the later sort time,
/// then the larger identifier, the UUIDv7 created later
/// (docs/adr/0035-journal-list.md, Sort).
int compareJournalOrder(Experience a, Experience b) {
  if (a.isFavorite != b.isFavorite) return a.isFavorite ? -1 : 1;
  final byTime = b.sortAt.compareTo(a.sortAt);
  return byTime != 0 ? byTime : b.id.compareTo(a.id);
}

/// The words of [query], each folded as the catalog search folds text
/// (`foldForSearch`), without the ones that fold to nothing, each once.
List<String> journalSearchTerms(String query) => [
  ...{
    for (final word in query.split(_space))
      if (foldForSearch(word) case final w when w.isNotEmpty) w,
  },
];

final RegExp _space = RegExp(r'\s+');

/// One experience as the list shows it.
@immutable
final class JournalEntry {
  new _(this.experience, List<Ingestion> ingestions, this._haystack)
    : ingestions = List.unmodifiable(ingestions),
      substances = List.unmodifiable({
        for (final i in ingestions) i.substanceRef,
      }),
      plannedOnly = Set.unmodifiable({
        for (final i in ingestions)
          if (ingestions.every(
            (o) => o.substanceRef != i.substanceRef || o.isPlanned,
          ))
            i.substanceRef,
      }),
      plannedCount = ingestions.where((i) => i.isPlanned).length,
      first =
          ingestions.where((i) => !i.isPlanned).firstOrNull ??
          ingestions.firstOrNull;

  /// The experience.
  final Experience experience;

  /// Its ingestions that could be read, by start, then identifier.
  final List<Ingestion> ingestions;

  /// Its substances by reference, each once, in the order first taken.
  final List<String> substances;

  /// The substances of [substances] whose every ingestion is planned.
  final Set<String> plannedOnly;

  /// How many of its ingestions are planned.
  final int plannedCount;

  /// The ingestion whose time and zone the card shows: the first one taken
  /// (the sort time, ADR 0018), the first planned one when every one is
  /// planned, null when none could be read.
  final Ingestion? first;

  /// Every searchable field, folded word by word, one field per line: a
  /// search word has neither spaces nor line breaks, so it matches inside
  /// one word of one field.
  final String _haystack;

  bool _matches(List<String> terms) => terms.every(_haystack.contains);
}

/// The journal list and its search (docs/SPEC.md, Journal;
/// docs/adr/0035-journal-list.md). Build once per change of the journal;
/// [search] only reads the prepared texts.
@immutable
final class JournalIndex {
  /// Prepares [experiences] with their [ingestions]; ingestions of an
  /// experience not given are left out.
  ///
  /// [customNames] are the readable names of the custom substances by id,
  /// [aliases] the dataset's aliases by canonical name. A substance is
  /// searched by its custom name, or else, unless its reference is a custom
  /// substance's id (whose name could not be read), by its stored canonical
  /// name and its aliases.
  factory({
    required Iterable<Experience> experiences,
    required Iterable<Ingestion> ingestions,
    Map<String, String> customNames = const {},
    Map<String, List<String>> aliases = const {},
  }) {
    final byExperience = <String, List<Ingestion>>{
      for (final e in experiences) e.id: [],
    };
    for (final i in ingestions) {
      byExperience[i.experienceId]?.add(i);
    }
    List<String> names(String ref) => switch (customNames[ref]) {
      final name? => [name],
      null when isUuidV7(ref) => const [],
      null => [ref, ...?aliases[ref]],
    };
    final entries = [
      for (final e in experiences.toList()..sort(compareJournalOrder))
        () {
          final own = byExperience[e.id]!
            ..sort((a, b) {
              final byStart = a.startAt.compareTo(b.startAt);
              return byStart != 0 ? byStart : a.id.compareTo(b.id);
            });
          final fields = [
            e.title,
            e.locationText,
            e.notes,
            for (final i in own) i.notes,
            for (final ref in {for (final i in own) i.substanceRef})
              ...names(ref),
          ];
          return JournalEntry._(e, own, fields.map(_foldField).join('\n'));
        }(),
    ];
    return JournalIndex._(List.unmodifiable(entries));
  }

  const new _(this.entries);

  /// Every experience, in list order.
  final List<JournalEntry> entries;

  /// The experiences in which every word of [query] matches inside a word
  /// of a title, location, notes (the experience's or an ingestion's) or
  /// substance name, accents and case ignored, in list order. A query with
  /// no word gives every experience.
  List<JournalEntry> search(String query) {
    final terms = journalSearchTerms(query);
    if (terms.isEmpty) return entries;
    return List.unmodifiable(entries.where((e) => e._matches(terms)));
  }
}

/// [text] folded word by word, the words kept apart by a space.
String _foldField(String text) => [
  for (final word in text.split(_space))
    if (foldForSearch(word) case final w when w.isNotEmpty) w,
].join(' ');
