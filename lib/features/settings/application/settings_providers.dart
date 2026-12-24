// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:zadrya/features/onboarding/application/app_database_provider.dart';
import 'package:zadrya/features/settings/data/settings_repository.dart';

export 'package:zadrya/features/settings/data/settings_repository.dart'
    show
        JournalView,
        LanguagePreference,
        SettingKey,
        SettingRead,
        SettingSource,
        SettingsRepository,
        SettingsStorageException,
        ThemePreference,
        TimelineTimeMode;

part 'settings_providers.g.dart';

/// The preferences store (docs/adr/0026-journal-data-layer.md, "Settings").
@Riverpod(keepAlive: true)
SettingsRepository settingsRepository(Ref ref) =>
    SettingsRepository(ref.watch(appDatabaseProvider));

/// The grouping window of new ingestions.
@riverpod
Stream<SettingRead<Duration>> groupingWindowSetting(Ref ref) =>
    ref.watch(settingsRepositoryProvider).watch(SettingKey.groupingWindow);

/// Whether widgets, Live Activities and notifications hide substance names,
/// for the switch in Settings only: an invalid value reads as the default,
/// so what shows names outside the app asks `substanceNamesVisibleProvider`
/// instead (docs/adr/0052-substance-names-outside-the-app.md).
@riverpod
Stream<SettingRead<bool>> hideSubstanceNamesSetting(Ref ref) =>
    ref.watch(settingsRepositoryProvider).watch(SettingKey.hideSubstanceNames);

/// Whether the user wants the live display (docs/adr/0062-live-display.md).
/// Absent means that the question has not been answered.
@riverpod
Stream<SettingRead<bool>> liveDisplayWantedSetting(Ref ref) =>
    ref.watch(settingsRepositoryProvider).watch(SettingKey.liveDisplayWanted);

/// How the timeline shows times.
@riverpod
Stream<SettingRead<TimelineTimeMode>> timelineTimeModeSetting(Ref ref) =>
    ref.watch(settingsRepositoryProvider).watch(SettingKey.timelineTimeMode);

/// The view the Journal tab opens on.
@riverpod
Stream<SettingRead<JournalView>> journalViewSetting(Ref ref) =>
    ref.watch(settingsRepositoryProvider).watch(SettingKey.journalView);

/// The app's theme (docs/adr/0029-settings-screen.md).
@riverpod
Stream<SettingRead<ThemePreference>> themePreferenceSetting(Ref ref) =>
    ref.watch(settingsRepositoryProvider).watch(SettingKey.themePreference);

/// The app's language (docs/adr/0029-settings-screen.md).
@riverpod
Stream<SettingRead<LanguagePreference>> languagePreferenceSetting(Ref ref) =>
    ref.watch(settingsRepositoryProvider).watch(SettingKey.languagePreference);

/// Whether automatic dataset update checks are on (ADR 0046).
@riverpod
Stream<SettingRead<bool>> datasetUpdatesEnabledSetting(Ref ref) => ref
    .watch(settingsRepositoryProvider)
    .watch(SettingKey.datasetUpdatesEnabled);
