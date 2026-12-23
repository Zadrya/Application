// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:zadrya/core/time/time_providers.dart';
import 'package:zadrya/features/journal/application/journal_providers.dart';
import 'package:zadrya/features/journal/domain/experience_grouping.dart';
import 'package:zadrya/features/settings/application/settings_providers.dart';
import 'package:zadrya/features/substances/application/substance_catalog.dart';
import 'package:zadrya/features/surfaces/application/name_visibility_provider.dart';
import 'package:zadrya/features/surfaces/domain/surface_content.dart';
import 'package:zadrya/features/surfaces/domain/surface_content_rule.dart';

export 'package:zadrya/features/surfaces/domain/surface_content.dart';

part 'surface_content_provider.g.dart';

/// What the surfaces outside the app show, computed again when the journal,
/// the dataset or a setting it reads changes, and null until all have been
/// read once (docs/adr/0053-content-of-surfaces-outside-the-app.md).
///
/// It does not follow the clock: the content stays true as time passes, and
/// whoever writes it invalidates this provider when the app comes back or
/// the content ends, to show another experience that is still active.
///
/// A journal that cannot be read gives [NothingActive], so that no name
/// stays on show on the word of an old read. Without custom substances a
/// custom name is hidden, without the dataset no duration is known, and
/// without the setting the window is the default.
@riverpod
SurfaceContent? surfaceContent(Ref ref) {
  final namesVisible = ref.watch(substanceNamesVisibleProvider);
  final journal = ref.watch(allIngestionsProvider);
  final custom = ref.watch(customSubstancesProvider);
  final catalog = ref.watch(substanceCatalogProvider);
  final window = ref.watch(groupingWindowSettingProvider);
  if (journal.hasError) return const NothingActive();
  if ([journal, custom, catalog, window].any(_isUnread)) return null;
  // An error that follows data keeps the old value, which may not hold.
  final substances = catalog.hasError ? null : catalog.requireValue;
  return surfaceContentAt(
    ref.watch(clockProvider).now(),
    ingestions: journal.requireValue.items,
    roasOf: (substance) => substances?.substance(substance)?.roas,
    customNames: custom.hasError
        ? const {}
        : {for (final s in custom.requireValue.items) s.id: s.name},
    window: window.hasError ? defaultGroupingWindow : window.requireValue.value,
    namesVisible: namesVisible,
  );
}

bool _isUnread(AsyncValue<Object?> state) => !state.hasError && !state.hasValue;
