// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:zadrya/core/time/time_providers.dart';
import 'package:zadrya/features/dataset/domain/models/substance_dataset.dart';
import 'package:zadrya/features/journal/application/journal_providers.dart';
import 'package:zadrya/features/journal/domain/experience_grouping.dart';
import 'package:zadrya/features/journal/domain/models/ingestion.dart';
import 'package:zadrya/features/settings/application/settings_providers.dart';
import 'package:zadrya/features/substances/application/substance_catalog.dart';
import 'package:zadrya/features/surfaces/application/name_visibility_provider.dart';
import 'package:zadrya/features/surfaces/domain/surface_content.dart';
import 'package:zadrya/features/surfaces/domain/surface_content_rule.dart';

export 'package:zadrya/features/surfaces/domain/surface_content.dart';

part 'surface_content_provider.g.dart';

/// What the surfaces outside the app show, computed again when the journal,
/// the dataset or a setting it reads changes
/// (docs/adr/0053-content-of-surfaces-outside-the-app.md).
///
/// Null while something it needs has not been read: at the start, and for a
/// moment when a dose begins a new experience or the dataset changes. That is
/// not [NothingActive]: a new value follows, and whoever writes the content
/// keeps the last one until then. If names were hidden meanwhile, a content
/// with a name is replaced at once by the one without, its end rounded up as
/// the ADR says.
///
/// It reads the doses that can still be active and the whole of their
/// experiences, never the whole journal.
///
/// It does not follow the clock: the content stays true as time passes, and
/// whoever writes it invalidates this provider when the app comes back and
/// when the content ends, to show another experience that is still active.
///
/// A journal that cannot be read gives [NothingActive], so that no name
/// stays on show on the word of an old read. Without custom substances a
/// custom name is hidden, without the dataset no duration is known, and
/// without the setting the window is the default.
@riverpod
SurfaceContent? surfaceContent(Ref ref) {
  final namesVisible = ref.watch(substanceNamesVisibleProvider);
  final custom = ref.watch(customSubstancesProvider);
  final catalog = ref.watch(substanceCatalogProvider);
  final windowRead = ref.watch(groupingWindowSettingProvider);
  // An error that follows data keeps the old value, which may not hold.
  final substances = catalog.hasError ? null : catalog.value;
  final window = windowRead.hasError
      ? defaultGroupingWindow
      : windowRead.value?.value;
  if (window == null || _isUnread(catalog)) return null;
  final now = ref.watch(clockProvider).now();
  final since = now.subtract(
    surfaceReach([
      for (final s in substances?.dataset.substances ?? const <Substance>[])
        ...s.roas,
    ], window),
  );
  final recent = ref.watch(
    // The start of the day, so that a new content does not start a new read.
    surfaceDosesProvider(DateTime.utc(since.year, since.month, since.day)),
  );
  if (recent.hasError) return const NothingActive();
  if (_isUnread(recent) || _isUnread(custom)) return null;
  final ingestions = <Ingestion>[];
  for (final id in {
    for (final i in recent.requireValue.items) i.experienceId,
  }) {
    final experience = ref.watch(experienceIngestionsProvider(id));
    if (experience.hasError) return const NothingActive();
    if (_isUnread(experience)) return null;
    ingestions.addAll(experience.requireValue.items);
  }
  return surfaceContentAt(
    now,
    ingestions: ingestions,
    roasOf: (substance) => substances?.substance(substance)?.roas,
    customNames: custom.hasError
        ? const {}
        : {for (final s in custom.requireValue.items) s.id: s.name},
    window: window,
    namesVisible: namesVisible,
  );
}

/// The ingestions taken at [from] or later, without an end, so that a dose
/// logged later is in it.
@riverpod
Stream<JournalRead<Ingestion>> surfaceDoses(Ref ref, DateTime from) => ref
    .watch(ingestionRepositoryProvider)
    .watchBetween(from, DateTime.utc(9999));

bool _isUnread(AsyncValue<Object?> state) => !state.hasError && !state.hasValue;
