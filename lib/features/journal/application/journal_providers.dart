// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:zadrya/core/time/time_providers.dart';
import 'package:zadrya/features/journal/data/custom_substance_repository.dart';
import 'package:zadrya/features/journal/data/experience_repository.dart';
import 'package:zadrya/features/journal/data/ingestion_repository.dart';
import 'package:zadrya/features/journal/data/journal_read.dart';
import 'package:zadrya/features/journal/data/journal_undo.dart';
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
export 'package:zadrya/features/journal/data/journal_undo.dart';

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

/// The deletes the experience screen can undo (UC-03).
@Riverpod(keepAlive: true)
JournalUndo journalUndo(Ref ref) => JournalUndo(
  ref.watch(appDatabaseProvider),
  ref.watch(ingestionRepositoryProvider),
);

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

/// How many ingestions and custom units refer to the custom substance [id].
@riverpod
Stream<CustomSubstanceUse> customSubstanceUse(Ref ref, String id) =>
    ref.watch(customSubstanceRepositoryProvider).watchUse(id);

/// Every custom unit, archived ones included.
@riverpod
Stream<JournalRead<CustomUnit>> customUnits(Ref ref) =>
    ref.watch(customSubstanceRepositoryProvider).watchUnits();

/// The ids of the custom units that an ingestion counts in.
@riverpod
Stream<Set<String>> usedCustomUnits(Ref ref) =>
    ref.watch(customSubstanceRepositoryProvider).watchUsedUnits();

/// The stable color of each substance, by substance reference.
@riverpod
Stream<Map<String, int>> substanceColors(Ref ref) =>
    ref.watch(ingestionRepositoryProvider).watchSubstanceColors();

/// The companions, one spelling per person, blank names left out
/// (docs/adr/0038-consumer-names.md).
@riverpod
Stream<List<String>> companionNames(Ref ref) =>
    ref.watch(ingestionRepositoryProvider).watchCompanionNames();
