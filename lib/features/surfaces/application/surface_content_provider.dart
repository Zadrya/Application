// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:isolate';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:meta/meta.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:zadrya/core/time/time_providers.dart';
import 'package:zadrya/features/dataset/application/active_dataset.dart';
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

/// What a content is computed from: plain values only, so that they can go to
/// another isolate.
@immutable
final class SurfaceInput {
  /// Creates the input.
  const new({
    required this.ingestions,
    required this.roas,
    required this.customNames,
    required this.window,
    required this.namesVisible,
  });

  /// The doses that can still be active, with the rest of their experiences.
  final List<Ingestion> ingestions;

  /// The dataset's routes of the substances of [ingestions].
  final Map<String, List<Roa>> roas;

  /// The names of the custom substances of [ingestions], by identifier.
  final Map<String, String> customNames;

  /// The grouping window.
  final Duration window;

  /// Whether a name may be shown.
  final bool namesVisible;
}

/// The content of [input] at [now].
SurfaceContent surfaceContentOf(SurfaceInput input, DateTime now) =>
    surfaceContentAt(
      now,
      ingestions: input.ingestions,
      roasOf: (substance) => input.roas[substance],
      customNames: input.customNames,
      window: input.window,
      namesVisible: input.namesVisible,
    );

/// Computes the content of a [SurfaceInput].
typedef SurfaceRunner = Future<SurfaceContent> Function(
  SurfaceInput input,
  DateTime now,
);

/// The app's [SurfaceRunner]: another isolate, since the curve of an
/// experience with many time ranges takes many frames
/// (docs/adr/0053-content-of-surfaces-outside-the-app.md, Providing it); tests
/// override it.
@Riverpod(keepAlive: true)
SurfaceRunner surfaceRunner(Ref ref) => _computeElsewhere;

// At the top level, so that the closure holds the input and nothing else.
Future<SurfaceContent> _computeElsewhere(SurfaceInput input, DateTime now) =>
    Isolate.run(() => surfaceContentOf(input, now));

/// What the surfaces outside the app show, computed again when the journal,
/// the dataset or a setting it reads changes
/// (docs/adr/0053-content-of-surfaces-outside-the-app.md).
///
/// Null while something it needs has not been read, and while the content is
/// computed: after every change. That is not [NothingActive]: a new value
/// follows, and whoever writes the content keeps the last one until then. If
/// names were hidden meanwhile, a content with a name is replaced at once by
/// the one without ([ActiveWithNames.withoutNames]).
///
/// It does not follow the clock: the content stays true as time passes, and
/// whoever writes it invalidates this provider when the content ends, to show
/// another experience that is still active, and calls [refresh] when the app
/// comes back.
///
/// A journal that cannot be read gives [NothingActive], so that no name
/// stays on show on the word of an old read, and so does a content that cannot
/// be computed. Without custom substances a custom name is hidden, without the
/// dataset no duration is known, and without the setting the window is the
/// default.
@riverpod
class SurfaceContentNotifier extends _$SurfaceContentNotifier {
  @override
  SurfaceContent? build() {
    final reading = ref.watch(surfaceReadingProvider);
    if (reading.isJournalUnreadable) return const NothingActive();
    if (reading.input case final input?) {
      var isCurrent = true;
      ref.onDispose(() => isCurrent = false);
      unawaited(_compute(input, () => isCurrent));
    }
    return null;
  }

  Future<void> _compute(SurfaceInput input, bool Function() isCurrent) async {
    final run = ref.watch(surfaceRunnerProvider);
    final now = ref.watch(clockProvider).now();
    SurfaceContent content;
    try {
      content = await run(input, now);
    } on Object {
      // Never its text, which can hold a name.
      content = const NothingActive();
    }
    if (isCurrent()) state = content;
  }

  /// Computes the content again, and reads again what could not be read: after
  /// Riverpod's last retry only a change of its table would.
  void refresh() {
    try {
      ref.read(surfaceReadingProvider).failed.forEach(ref.invalidate);
    } on Object {
      // It failed as a whole: read again from the beginning, below.
    }
    ref
      ..invalidate(surfaceReadingProvider)
      ..invalidateSelf();
  }
}

/// What has been read for the content so far.
@immutable
final class SurfaceReading {
  /// Creates the reading.
  const new({
    this.input,
    this.isJournalUnreadable = false,
    this.failed = const [],
  });

  /// Null while something has not been read, or when the journal cannot be.
  final SurfaceInput? input;

  /// Whether the doses could not be read.
  final bool isJournalUnreadable;

  /// The providers whose read failed.
  final List<ProviderOrFamily> failed;
}

/// Reads the doses that can still be active and the whole of their
/// experiences, never the whole journal, and the settings and names they need.
@riverpod
SurfaceReading surfaceReading(Ref ref) {
  final namesVisible = ref.watch(substanceNamesVisibleProvider);
  final custom = ref.watch(customSubstancesProvider);
  final catalog = ref.watch(substanceCatalogProvider);
  final windowRead = ref.watch(groupingWindowSettingProvider);
  final failed = <ProviderOrFamily>[
    if (ref.watch(hideSubstanceNamesSettingProvider.select((s) => s.hasError)))
      hideSubstanceNamesSettingProvider,
    if (custom.hasError) customSubstancesProvider,
    if (catalog.hasError) activeDatasetProvider,
    if (windowRead.hasError) groupingWindowSettingProvider,
  ];
  // An error that follows data keeps the old value, which may not hold.
  final substances = catalog.hasError ? null : catalog.value;
  final window = windowRead.hasError
      ? defaultGroupingWindow
      : windowRead.value?.value;
  if (window == null || _isUnread(catalog)) {
    return SurfaceReading(failed: failed);
  }
  final now = ref.watch(clockProvider).now();
  final since = now.subtract(
    surfaceReach([
      for (final s in substances?.dataset.substances ?? const <Substance>[])
        ...s.roas,
    ], window),
  );
  // The start of the day, so that a new content does not start a new read.
  final doses = surfaceDosesProvider(
    DateTime.utc(since.year, since.month, since.day),
  );
  final recent = ref.watch(doses);
  if (recent.hasError) {
    return SurfaceReading(
      isJournalUnreadable: true,
      failed: [...failed, doses],
    );
  }
  if (_isUnread(recent) || _isUnread(custom)) {
    return SurfaceReading(failed: failed);
  }
  final ingestions = <Ingestion>[];
  for (final id in {
    for (final i in recent.requireValue.items) i.experienceId,
  }) {
    final ofExperience = experienceIngestionsProvider(id);
    final experience = ref.watch(ofExperience);
    if (experience.hasError) {
      return SurfaceReading(
        isJournalUnreadable: true,
        failed: [...failed, ofExperience],
      );
    }
    if (_isUnread(experience)) return SurfaceReading(failed: failed);
    ingestions.addAll(experience.requireValue.items);
  }
  final refs = {for (final i in ingestions) i.substanceRef};
  return SurfaceReading(
    failed: failed,
    input: SurfaceInput(
      ingestions: ingestions,
      roas: {for (final r in refs) r: ?substances?.substance(r)?.roas},
      customNames: {
        if (!custom.hasError)
          for (final s in custom.requireValue.items)
            if (refs.contains(s.id)) s.id: s.name,
      },
      window: window,
      namesVisible: namesVisible,
    ),
  );
}

/// The ingestions taken at [from] or later, without an end, so that a dose
/// logged later is in it.
@riverpod
Stream<JournalRead<Ingestion>> surfaceDoses(Ref ref, DateTime from) => ref
    .watch(ingestionRepositoryProvider)
    .watchBetween(from, DateTime.utc(9999));

bool _isUnread(AsyncValue<Object?> state) => !state.hasError && !state.hasValue;
