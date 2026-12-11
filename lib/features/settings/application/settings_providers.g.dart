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

/// Whether widgets, Live Activities and notifications hide substance names.

@ProviderFor(hideSubstanceNamesSetting)
final hideSubstanceNamesSettingProvider = HideSubstanceNamesSettingProvider._();

/// Whether widgets, Live Activities and notifications hide substance names.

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
  /// Whether widgets, Live Activities and notifications hide substance names.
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
