// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:zadrya/features/settings/application/settings_providers.dart';
import 'package:zadrya/features/surfaces/domain/name_visibility.dart';

part 'name_visibility_provider.g.dart';

/// Whether substance names may be shown outside the app: the only thing a
/// widget, a notification or a Live Activity asks to know it
/// (docs/adr/0052-substance-names-outside-the-app.md).
///
/// False until the setting has been read, and whenever it cannot be. Listen
/// to it rather than reading it once, and update what is already on show
/// when it changes.
@riverpod
bool substanceNamesVisible(Ref ref) => mayShowSubstanceNames(
  _readingOf(ref.watch(hideSubstanceNamesSettingProvider)),
);

/// Whether the setting has been read, or could not be: false only until the
/// first answer. Until then [substanceNamesVisible] is false without knowing,
/// so names that are already on show wait for this before they are removed.
/// It never says that a name may be shown.
@riverpod
bool substanceNamesDecided(Ref ref) {
  final state = ref.watch(hideSubstanceNamesSettingProvider);
  return state.hasValue || state.hasError;
}

HideNamesReading _readingOf(AsyncValue<SettingRead<bool>> state) {
  // An error or a reload keeps the old value, which may no longer hold.
  if (state.hasError || state.isLoading) return HideNamesReading.unread;
  return switch (state.value) {
    null => HideNamesReading.unread,
    SettingRead(source: SettingSource.absent) => HideNamesReading.absent,
    SettingRead(source: SettingSource.invalid) => HideNamesReading.invalid,
    SettingRead(source: SettingSource.stored, :final value) =>
      value ? HideNamesReading.on : HideNamesReading.off,
  };
}
