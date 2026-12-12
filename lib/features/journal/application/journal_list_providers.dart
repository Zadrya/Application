// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart' show WidgetRef;
import 'package:meta/meta.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:zadrya/features/journal/application/journal_providers.dart';
import 'package:zadrya/features/journal/domain/journal_list.dart';
import 'package:zadrya/features/journal/domain/models/custom_substance.dart';
import 'package:zadrya/features/substances/application/substance_catalog.dart';

export 'package:zadrya/features/journal/domain/journal_list.dart';

part 'journal_list_providers.g.dart';

/// The journal list with its search index and what the screen must say
/// about the reads, built once per change of the journal or the dataset
/// (docs/adr/0035-journal-list.md).
@immutable
final class JournalListSource {
  /// Creates the source.
  new({
    required this.index,
    required this.unreadable,
    required Set<String> zoneUnreadable,
    required Map<String, String> customNames,
    required this.aliasesUnavailable,
    required this.namesUnavailable,
  }) : zoneUnreadable = Set.unmodifiable(zoneUnreadable),
       customNames = Map.unmodifiable(customNames);

  /// The experiences in list order, and the search.
  final JournalIndex index;

  /// How many rows of the experiences, ingestions and custom substances
  /// could not be read: they are not shown and the search cannot find them.
  final int unreadable;

  /// The ingestions whose stored zone could not be read (read as `UTC`).
  final Set<String> zoneUnreadable;

  /// The readable names of the custom substances, by id.
  final Map<String, String> customNames;

  /// Whether the dataset could not be read, so substances are searched by
  /// their stored names only, without aliases.
  final bool aliasesUnavailable;

  /// Whether the custom substances could not be read at all, so their names
  /// are shown as unavailable and the search cannot find them.
  final bool namesUnavailable;
}

/// The journal list. Fails when the experiences or the ingestions cannot be
/// read, so the screen never shows an empty journal for a read that failed;
/// a dataset or custom substances that cannot be read only lose the aliases
/// or the custom names, and the screen says so (as the calendar does).
///
/// The dataset is never waited for: until it is read, the list is built
/// without its aliases, and it is built again once the dataset arrives
/// (docs/adr/0035-journal-list.md, Failing closed).
@riverpod
Future<JournalListSource> journalListSource(Ref ref) async {
  // The error first: in Riverpod 3 an error after data keeps the old value.
  final catalogRead = ref.watch(substanceCatalogProvider);
  final catalog = catalogRead.hasError ? null : catalogRead.value;
  final experiences = await ref.watch(experiencesProvider.future);
  final ingestions = await ref.watch(allIngestionsProvider.future);
  JournalRead<CustomSubstance>? customs;
  try {
    customs = await ref.watch(customSubstancesProvider.future);
  } on Object {
    customs = null;
  }
  final customNames = {
    for (final s in customs?.items ?? const <CustomSubstance>[]) s.id: s.name,
  };
  final problems = [
    ...experiences.problems,
    ...ingestions.problems,
    ...?customs?.problems,
  ];
  return JournalListSource(
    index: JournalIndex(
      experiences: experiences.items,
      ingestions: ingestions.items,
      customNames: customNames,
      aliases: {
        if (catalog != null)
          for (final ref in {for (final i in ingestions.items) i.substanceRef})
            if (catalog.substance(ref) case final substance?)
              ref: substance.aliases,
      },
    ),
    unreadable: problems.whereType<SkippedRow>().toSet().length,
    zoneUnreadable: {
      for (final p in problems.whereType<ZoneReadAsUtc>()) p.rowId,
    },
    customNames: customNames,
    aliasesUnavailable: catalogRead.hasError,
    namesUnavailable: customs == null,
  );
}

/// Reads the journal again for the list after a failure.
void retryJournalListReads(WidgetRef ref) {
  ref
    ..invalidate(experiencesProvider)
    ..invalidate(allIngestionsProvider)
    ..invalidate(customSubstancesProvider)
    ..invalidate(journalListSourceProvider);
}

/// Reads the custom substances again for the list, after their names could
/// not be read; the list is rebuilt with them when they can.
void retryCustomSubstanceNames(WidgetRef ref) =>
    ref.invalidate(customSubstancesProvider);
