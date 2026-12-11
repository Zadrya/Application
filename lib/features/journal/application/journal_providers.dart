// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:zadrya/core/time/time_providers.dart';
import 'package:zadrya/features/journal/data/custom_substance_repository.dart';
import 'package:zadrya/features/journal/data/experience_repository.dart';
import 'package:zadrya/features/journal/data/ingestion_repository.dart';
import 'package:zadrya/features/journal/data/journal_read.dart';
import 'package:zadrya/features/journal/domain/logging_rules.dart';
import 'package:zadrya/features/journal/domain/models/custom_substance.dart';
import 'package:zadrya/features/journal/domain/models/custom_unit.dart';
import 'package:zadrya/features/journal/domain/models/experience.dart';
import 'package:zadrya/features/journal/domain/models/ingestion.dart';
import 'package:zadrya/features/journal/domain/models/shulgin_rating.dart';
import 'package:zadrya/features/journal/domain/models/timed_note.dart';
import 'package:zadrya/features/onboarding/application/app_database_provider.dart';
import 'package:zadrya/features/settings/application/settings_providers.dart';

export 'package:zadrya/features/journal/data/custom_substance_repository.dart';
export 'package:zadrya/features/journal/data/experience_repository.dart';
export 'package:zadrya/features/journal/data/ingestion_repository.dart';
export 'package:zadrya/features/journal/data/journal_exception.dart';
export 'package:zadrya/features/journal/data/journal_read.dart';

part 'journal_providers.g.dart';

/// Ingestions and substance colors; logging reads the user's grouping
/// window at each log.
@Riverpod(keepAlive: true)
IngestionRepository ingestionRepository(Ref ref) => IngestionRepository(
  database: ref.watch(appDatabaseProvider),
  clock: ref.watch(clockProvider),
  groupingWindow: ref.watch(settingsRepositoryProvider).groupingWindow,
);

/// Experiences, their ratings and timed notes.
@Riverpod(keepAlive: true)
ExperienceRepository experienceRepository(Ref ref) =>
    ExperienceRepository(ref.watch(appDatabaseProvider));

/// Custom substances and custom units.
@Riverpod(keepAlive: true)
CustomSubstanceRepository customSubstanceRepository(Ref ref) =>
    CustomSubstanceRepository(
      ref.watch(appDatabaseProvider),
      clock: ref.watch(clockProvider),
    );

/// The journal list: favorites first, then newest first.
@riverpod
Stream<JournalRead<Experience>> experiences(Ref ref) =>
    ref.watch(experienceRepositoryProvider).watchAll();

/// One experience: one item, or none once it is deleted.
@riverpod
Stream<JournalRead<Experience>> experience(Ref ref, String id) =>
    ref.watch(experienceRepositoryProvider).watchOne(id);

/// The ingestions of one experience, oldest first.
@riverpod
Stream<JournalRead<Ingestion>> experienceIngestions(
  Ref ref,
  String experienceId,
) => ref.watch(ingestionRepositoryProvider).watchForExperience(experienceId);

/// Every ingestion, oldest first (search, calendar, stats, tolerance).
@riverpod
Stream<JournalRead<Ingestion>> allIngestions(Ref ref) =>
    ref.watch(ingestionRepositoryProvider).watchAll();

/// The Shulgin ratings of one experience, in time order.
@riverpod
Stream<JournalRead<ShulginRating>> experienceRatings(
  Ref ref,
  String experienceId,
) => ref.watch(experienceRepositoryProvider).watchRatings(experienceId);

/// The timed notes of one experience, in time order.
@riverpod
Stream<JournalRead<TimedNote>> experienceTimedNotes(
  Ref ref,
  String experienceId,
) => ref.watch(experienceRepositoryProvider).watchTimedNotes(experienceId);

/// Every custom substance, by name.
@riverpod
Stream<JournalRead<CustomSubstance>> customSubstances(Ref ref) =>
    ref.watch(customSubstanceRepositoryProvider).watchSubstances();

/// Every custom unit, archived ones included.
@riverpod
Stream<JournalRead<CustomUnit>> customUnits(Ref ref) =>
    ref.watch(customSubstanceRepositoryProvider).watchUnits();

/// The stable color of each substance, by substance reference.
@riverpod
Stream<Map<String, int>> substanceColors(Ref ref) =>
    ref.watch(ingestionRepositoryProvider).watchSubstanceColors();

/// The companions' names for the consumer picker, folded as logging folds
/// them (`normalizeConsumerName`): no blank name, and one entry for the
/// spellings that differ only in case or white space.
@riverpod
Stream<List<String>> companionNames(Ref ref) => ref
    .watch(ingestionRepositoryProvider)
    .watchCompanionNames()
    .map(foldCompanionNames);

/// The companions' names as logging folds them: blank names left out, white
/// space trimmed and collapsed, and names that differ only in case shown
/// once, with the spelling `normalizeConsumerName` picks for them; sorted.
/// [also] are more stored names (the consumers of ingestions) to fold with.
List<String> foldCompanionNames(
  Iterable<String> stored, {
  Iterable<String> also = const [],
}) {
  final known = cleanConsumerNames([...stored, ...also]);
  return ({for (final name in stored) ?normalizeConsumerName(name, known)}
      .toList()
    ..sort());
}

/// [names] with white space trimmed and collapsed, blank ones left out.
List<String> cleanConsumerNames(Iterable<String> names) => [
  for (final name in names) ?normalizeConsumerName(name, const []),
];
