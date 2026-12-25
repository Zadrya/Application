// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:zadrya/features/journal/application/journal_providers.dart';
import 'package:zadrya/features/journal/domain/consumer_names.dart';
import 'package:zadrya/features/settings/application/settings_providers.dart';
import 'package:zadrya/features/surfaces/application/live_display_controller.dart';

part 'live_display_question.g.dart';

/// Whether this phone can have a live display, also one the user does not
/// allow yet. Without it nothing in the app mentions one
/// (docs/adr/0062-live-display.md, "The answer").
@riverpod
bool liveDisplayOffered(Ref ref) =>
    switch (ref.watch(liveDisplayControllerProvider)) {
      null || LiveDisplayState.unsupported => false,
      LiveDisplayState.notAllowed ||
      LiveDisplayState.onShow ||
      LiveDisplayState.nothing ||
      LiveDisplayState.endedByUser ||
      LiveDisplayState.endedBySystem ||
      LiveDisplayState.unknown => true,
    };

/// Whether to ask now if the user wants the live display: once the journal
/// has a dose of theirs, and only while nothing is stored. An answer that
/// cannot be read or understood is not asked for again: Settings says so.
@riverpod
bool liveDisplayQuestionDue(Ref ref) {
  if (!ref.watch(liveDisplayOfferedProvider)) return false;
  final answer = ref.watch(liveDisplayWantedSettingProvider);
  if (answer.hasError ||
      answer.isLoading ||
      answer.value?.source != SettingSource.absent) {
    return false;
  }
  final ingestions = ref.watch(allIngestionsProvider);
  if (ingestions.hasError) return false;
  return ingestions.value?.items.any(
        (i) => !i.isPlanned && sameConsumer(i.consumerName, null),
      ) ??
      false;
}
