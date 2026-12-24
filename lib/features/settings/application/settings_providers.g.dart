// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'settings_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The preferences store (docs/adr/0026-journal-data-layer.md, "Settings").

@ProviderFor(settingsRepository)
final settingsRepositoryProvider = SettingsRepositoryProvider._();

/// The preferences store (docs/adr/0026-journal-data-layer.md, "Settings").

final class SettingsRepositoryProvider
    extends
        $FunctionalProvider<
          SettingsRepository,
          SettingsRepository,
          SettingsRepository
        >
    with $Provider<SettingsRepository> {
  /// The preferences store (docs/adr/0026-journal-data-layer.md, "Settings").
  SettingsRepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'settingsRepositoryProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$settingsRepositoryHash();

  @$internal
  @override
  $ProviderElement<SettingsRepository> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  SettingsRepository create(Ref ref) {
    return settingsRepository(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(SettingsRepository value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<SettingsRepository>(value),
    );
  }
}

String _$settingsRepositoryHash() =>
    r'2de17899c89cd144d3e134172002d79d8b2f2dfd';

/// The grouping window of new ingestions.

@ProviderFor(groupingWindowSetting)
final groupingWindowSettingProvider = GroupingWindowSettingProvider._();

/// The grouping window of new ingestions.

final class GroupingWindowSettingProvider
    extends
        $FunctionalProvider<
          AsyncValue<SettingRead<Duration>>,
          SettingRead<Duration>,
          Stream<SettingRead<Duration>>
        >
    with
        $FutureModifier<SettingRead<Duration>>,
        $StreamProvider<SettingRead<Duration>> {
  /// The grouping window of new ingestions.
  GroupingWindowSettingProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'groupingWindowSettingProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$groupingWindowSettingHash();

  @$internal
  @override
  $StreamProviderElement<SettingRead<Duration>> $createElement(
    $ProviderPointer pointer,
  ) => $StreamProviderElement(pointer);

  @override
  Stream<SettingRead<Duration>> create(Ref ref) {
    return groupingWindowSetting(ref);
  }
}

String _$groupingWindowSettingHash() =>
    r'647ebe4da91fca947e4e2bb28ba692957917e002';

/// Whether widgets, Live Activities and notifications hide substance names,
/// for the switch in Settings only: an invalid value reads as the default,
/// so what shows names outside the app asks `substanceNamesVisibleProvider`
/// instead (docs/adr/0052-substance-names-outside-the-app.md).

@ProviderFor(hideSubstanceNamesSetting)
final hideSubstanceNamesSettingProvider = HideSubstanceNamesSettingProvider._();

/// Whether widgets, Live Activities and notifications hide substance names,
/// for the switch in Settings only: an invalid value reads as the default,
/// so what shows names outside the app asks `substanceNamesVisibleProvider`
/// instead (docs/adr/0052-substance-names-outside-the-app.md).

final class HideSubstanceNamesSettingProvider
    extends
        $FunctionalProvider<
          AsyncValue<SettingRead<bool>>,
          SettingRead<bool>,
          Stream<SettingRead<bool>>
        >
    with
        $FutureModifier<SettingRead<bool>>,
        $StreamProvider<SettingRead<bool>> {
  /// Whether widgets, Live Activities and notifications hide substance names,
  /// for the switch in Settings only: an invalid value reads as the default,
  /// so what shows names outside the app asks `substanceNamesVisibleProvider`
  /// instead (docs/adr/0052-substance-names-outside-the-app.md).
  HideSubstanceNamesSettingProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'hideSubstanceNamesSettingProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$hideSubstanceNamesSettingHash();

  @$internal
  @override
  $StreamProviderElement<SettingRead<bool>> $createElement(
    $ProviderPointer pointer,
  ) => $StreamProviderElement(pointer);

  @override
  Stream<SettingRead<bool>> create(Ref ref) {
    return hideSubstanceNamesSetting(ref);
  }
}

String _$hideSubstanceNamesSettingHash() =>
    r'b2a116a66726245383790422722be2432c583d84';

/// Whether the user wants the live display (docs/adr/0062-live-display.md).
/// Absent means that the question has not been answered.

@ProviderFor(liveDisplayWantedSetting)
final liveDisplayWantedSettingProvider = LiveDisplayWantedSettingProvider._();

/// Whether the user wants the live display (docs/adr/0062-live-display.md).
/// Absent means that the question has not been answered.

final class LiveDisplayWantedSettingProvider
    extends
        $FunctionalProvider<
          AsyncValue<SettingRead<bool>>,
          SettingRead<bool>,
          Stream<SettingRead<bool>>
        >
    with
        $FutureModifier<SettingRead<bool>>,
        $StreamProvider<SettingRead<bool>> {
  /// Whether the user wants the live display (docs/adr/0062-live-display.md).
  /// Absent means that the question has not been answered.
  LiveDisplayWantedSettingProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'liveDisplayWantedSettingProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$liveDisplayWantedSettingHash();

  @$internal
  @override
  $StreamProviderElement<SettingRead<bool>> $createElement(
    $ProviderPointer pointer,
  ) => $StreamProviderElement(pointer);

  @override
  Stream<SettingRead<bool>> create(Ref ref) {
    return liveDisplayWantedSetting(ref);
  }
}

String _$liveDisplayWantedSettingHash() =>
    r'b7dce8eb1d989fb3f8a3973b80cc83417cf9972b';

/// How the timeline shows times.

@ProviderFor(timelineTimeModeSetting)
final timelineTimeModeSettingProvider = TimelineTimeModeSettingProvider._();

/// How the timeline shows times.

final class TimelineTimeModeSettingProvider
    extends
        $FunctionalProvider<
          AsyncValue<SettingRead<TimelineTimeMode>>,
          SettingRead<TimelineTimeMode>,
          Stream<SettingRead<TimelineTimeMode>>
        >
    with
        $FutureModifier<SettingRead<TimelineTimeMode>>,
        $StreamProvider<SettingRead<TimelineTimeMode>> {
  /// How the timeline shows times.
  TimelineTimeModeSettingProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'timelineTimeModeSettingProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$timelineTimeModeSettingHash();

  @$internal
  @override
  $StreamProviderElement<SettingRead<TimelineTimeMode>> $createElement(
    $ProviderPointer pointer,
  ) => $StreamProviderElement(pointer);

  @override
  Stream<SettingRead<TimelineTimeMode>> create(Ref ref) {
    return timelineTimeModeSetting(ref);
  }
}

String _$timelineTimeModeSettingHash() =>
    r'decee607fc4954f1bd1bc2a5b1a2961ebd352fc5';

/// The view the Journal tab opens on.

@ProviderFor(journalViewSetting)
final journalViewSettingProvider = JournalViewSettingProvider._();

/// The view the Journal tab opens on.

final class JournalViewSettingProvider
    extends
        $FunctionalProvider<
          AsyncValue<SettingRead<JournalView>>,
          SettingRead<JournalView>,
          Stream<SettingRead<JournalView>>
        >
    with
        $FutureModifier<SettingRead<JournalView>>,
        $StreamProvider<SettingRead<JournalView>> {
  /// The view the Journal tab opens on.
  JournalViewSettingProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'journalViewSettingProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$journalViewSettingHash();

  @$internal
  @override
  $StreamProviderElement<SettingRead<JournalView>> $createElement(
    $ProviderPointer pointer,
  ) => $StreamProviderElement(pointer);

  @override
  Stream<SettingRead<JournalView>> create(Ref ref) {
    return journalViewSetting(ref);
  }
}

String _$journalViewSettingHash() =>
    r'2631a84036bb9936a6922eed1bd87c3e7e1bce10';

/// The app's theme (docs/adr/0029-settings-screen.md).

@ProviderFor(themePreferenceSetting)
final themePreferenceSettingProvider = ThemePreferenceSettingProvider._();

/// The app's theme (docs/adr/0029-settings-screen.md).

final class ThemePreferenceSettingProvider
    extends
        $FunctionalProvider<
          AsyncValue<SettingRead<ThemePreference>>,
          SettingRead<ThemePreference>,
          Stream<SettingRead<ThemePreference>>
        >
    with
        $FutureModifier<SettingRead<ThemePreference>>,
        $StreamProvider<SettingRead<ThemePreference>> {
  /// The app's theme (docs/adr/0029-settings-screen.md).
  ThemePreferenceSettingProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'themePreferenceSettingProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$themePreferenceSettingHash();

  @$internal
  @override
  $StreamProviderElement<SettingRead<ThemePreference>> $createElement(
    $ProviderPointer pointer,
  ) => $StreamProviderElement(pointer);

  @override
  Stream<SettingRead<ThemePreference>> create(Ref ref) {
    return themePreferenceSetting(ref);
  }
}

String _$themePreferenceSettingHash() =>
    r'c3c9b48726670dd8b304a0eb510ae7fe20c9b722';

/// The app's language (docs/adr/0029-settings-screen.md).

@ProviderFor(languagePreferenceSetting)
final languagePreferenceSettingProvider = LanguagePreferenceSettingProvider._();

/// The app's language (docs/adr/0029-settings-screen.md).

final class LanguagePreferenceSettingProvider
    extends
        $FunctionalProvider<
          AsyncValue<SettingRead<LanguagePreference>>,
          SettingRead<LanguagePreference>,
          Stream<SettingRead<LanguagePreference>>
        >
    with
        $FutureModifier<SettingRead<LanguagePreference>>,
        $StreamProvider<SettingRead<LanguagePreference>> {
  /// The app's language (docs/adr/0029-settings-screen.md).
  LanguagePreferenceSettingProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'languagePreferenceSettingProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$languagePreferenceSettingHash();

  @$internal
  @override
  $StreamProviderElement<SettingRead<LanguagePreference>> $createElement(
    $ProviderPointer pointer,
  ) => $StreamProviderElement(pointer);

  @override
  Stream<SettingRead<LanguagePreference>> create(Ref ref) {
    return languagePreferenceSetting(ref);
  }
}

String _$languagePreferenceSettingHash() =>
    r'9296f49be27147f3f66ab66a30c625a724df591e';

/// Whether automatic dataset update checks are on (ADR 0046).

@ProviderFor(datasetUpdatesEnabledSetting)
final datasetUpdatesEnabledSettingProvider =
    DatasetUpdatesEnabledSettingProvider._();

/// Whether automatic dataset update checks are on (ADR 0046).

final class DatasetUpdatesEnabledSettingProvider
    extends
        $FunctionalProvider<
          AsyncValue<SettingRead<bool>>,
          SettingRead<bool>,
          Stream<SettingRead<bool>>
        >
    with
        $FutureModifier<SettingRead<bool>>,
        $StreamProvider<SettingRead<bool>> {
  /// Whether automatic dataset update checks are on (ADR 0046).
  DatasetUpdatesEnabledSettingProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'datasetUpdatesEnabledSettingProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$datasetUpdatesEnabledSettingHash();

  @$internal
  @override
  $StreamProviderElement<SettingRead<bool>> $createElement(
    $ProviderPointer pointer,
  ) => $StreamProviderElement(pointer);

  @override
  Stream<SettingRead<bool>> create(Ref ref) {
    return datasetUpdatesEnabledSetting(ref);
  }
}

String _$datasetUpdatesEnabledSettingHash() =>
    r'7fc3dfecd5498195d4e51b05eada6de9a08d46f9';
