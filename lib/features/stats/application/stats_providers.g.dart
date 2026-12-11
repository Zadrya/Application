// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'stats_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The journal and the dataset the stats screens read, through the
/// journal's data layer (docs/adr/0026-journal-data-layer.md). Any read
/// that fails, also after data was shown, makes the whole result an error,
/// so the screens never show stats or tolerance built from part of the
/// journal (docs/adr/0033-stats-and-tolerance-screens.md).

@ProviderFor(statsJournal)
final statsJournalProvider = StatsJournalProvider._();

/// The journal and the dataset the stats screens read, through the
/// journal's data layer (docs/adr/0026-journal-data-layer.md). Any read
/// that fails, also after data was shown, makes the whole result an error,
/// so the screens never show stats or tolerance built from part of the
/// journal (docs/adr/0033-stats-and-tolerance-screens.md).

final class StatsJournalProvider
    extends
        $FunctionalProvider<
          AsyncValue<StatsJournal>,
          StatsJournal,
          FutureOr<StatsJournal>
        >
    with $FutureModifier<StatsJournal>, $FutureProvider<StatsJournal> {
  /// The journal and the dataset the stats screens read, through the
  /// journal's data layer (docs/adr/0026-journal-data-layer.md). Any read
  /// that fails, also after data was shown, makes the whole result an error,
  /// so the screens never show stats or tolerance built from part of the
  /// journal (docs/adr/0033-stats-and-tolerance-screens.md).
  StatsJournalProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'statsJournalProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$statsJournalHash();

  @$internal
  @override
  $FutureProviderElement<StatsJournal> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<StatsJournal> create(Ref ref) {
    return statsJournal(ref);
  }
}

String _$statsJournalHash() => r'1f5f036a8470890f3fb6f203be51a9668f7b2861';

/// The current instant, read now and again every [statsClockTick] while a
/// stats screen is open; the screens also invalidate it when the app
/// resumes.

@ProviderFor(statsClock)
final statsClockProvider = StatsClockProvider._();

/// The current instant, read now and again every [statsClockTick] while a
/// stats screen is open; the screens also invalidate it when the app
/// resumes.

final class StatsClockProvider
    extends
        $FunctionalProvider<AsyncValue<DateTime>, DateTime, Stream<DateTime>>
    with $FutureModifier<DateTime>, $StreamProvider<DateTime> {
  /// The current instant, read now and again every [statsClockTick] while a
  /// stats screen is open; the screens also invalidate it when the app
  /// resumes.
  StatsClockProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'statsClockProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$statsClockHash();

  @$internal
  @override
  $StreamProviderElement<DateTime> $createElement($ProviderPointer pointer) =>
      $StreamProviderElement(pointer);

  @override
  Stream<DateTime> create(Ref ref) {
    return statsClock(ref);
  }
}

String _$statsClockHash() => r'8fb7cc4b04f026b5d11ca57dfca50fa2ba29aa7e';

/// The journal at the current instant in the device's zone.

@ProviderFor(statsSources)
final statsSourcesProvider = StatsSourcesProvider._();

/// The journal at the current instant in the device's zone.

final class StatsSourcesProvider
    extends
        $FunctionalProvider<
          AsyncValue<StatsSources>,
          StatsSources,
          FutureOr<StatsSources>
        >
    with $FutureModifier<StatsSources>, $FutureProvider<StatsSources> {
  /// The journal at the current instant in the device's zone.
  StatsSourcesProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'statsSourcesProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$statsSourcesHash();

  @$internal
  @override
  $FutureProviderElement<StatsSources> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<StatsSources> create(Ref ref) {
    return statsSources(ref);
  }
}

String _$statsSourcesHash() => r'3427ce1b0913f243711c34285251ccfec02b9027';

/// The overview for one choice of period, year, consumer and week start,
/// computed once per sources; null until the sources are read.

@ProviderFor(statsOverviewView)
final statsOverviewViewProvider = StatsOverviewViewFamily._();

/// The overview for one choice of period, year, consumer and week start,
/// computed once per sources; null until the sources are read.

final class StatsOverviewViewProvider
    extends $FunctionalProvider<StatsOverview?, StatsOverview?, StatsOverview?>
    with $Provider<StatsOverview?> {
  /// The overview for one choice of period, year, consumer and week start,
  /// computed once per sources; null until the sources are read.
  StatsOverviewViewProvider._({
    required StatsOverviewViewFamily super.from,
    required ({
      StatsPeriodKind kind,
      int firstWeekday,
      int? year,
      String? consumer,
    })
    super.argument,
  }) : super(
         retry: null,
         name: r'statsOverviewViewProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$statsOverviewViewHash();

  @override
  String toString() {
    return r'statsOverviewViewProvider'
        ''
        '$argument';
  }

  @$internal
  @override
  $ProviderElement<StatsOverview?> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  StatsOverview? create(Ref ref) {
    final argument =
        this.argument
            as ({
              StatsPeriodKind kind,
              int firstWeekday,
              int? year,
              String? consumer,
            });
    return statsOverviewView(
      ref,
      kind: argument.kind,
      firstWeekday: argument.firstWeekday,
      year: argument.year,
      consumer: argument.consumer,
    );
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(StatsOverview? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<StatsOverview?>(value),
    );
  }

  @override
  bool operator ==(Object other) {
    return other is StatsOverviewViewProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$statsOverviewViewHash() => r'430b737a364ef2928fe94b4804cdcbc9a84769e4';

/// The overview for one choice of period, year, consumer and week start,
/// computed once per sources; null until the sources are read.

final class StatsOverviewViewFamily extends $Family
    with
        $FunctionalFamilyOverride<
          StatsOverview?,
          ({
            StatsPeriodKind kind,
            int firstWeekday,
            int? year,
            String? consumer,
          })
        > {
  StatsOverviewViewFamily._()
    : super(
        retry: null,
        name: r'statsOverviewViewProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// The overview for one choice of period, year, consumer and week start,
  /// computed once per sources; null until the sources are read.

  StatsOverviewViewProvider call({
    required StatsPeriodKind kind,
    required int firstWeekday,
    int? year,
    String? consumer,
  }) => StatsOverviewViewProvider._(
    argument: (
      kind: kind,
      firstWeekday: firstWeekday,
      year: year,
      consumer: consumer,
    ),
    from: this,
  );

  @override
  String toString() => r'statsOverviewViewProvider';
}

/// The tolerance view of a substance ([isClass] false, [target] its
/// reference) or of a cross-tolerance class ([target] its id) for
/// [consumer], computed once per sources; null until they are read.

@ProviderFor(statsToleranceView)
final statsToleranceViewProvider = StatsToleranceViewFamily._();

/// The tolerance view of a substance ([isClass] false, [target] its
/// reference) or of a cross-tolerance class ([target] its id) for
/// [consumer], computed once per sources; null until they are read.

final class StatsToleranceViewProvider
    extends $FunctionalProvider<ToleranceView?, ToleranceView?, ToleranceView?>
    with $Provider<ToleranceView?> {
  /// The tolerance view of a substance ([isClass] false, [target] its
  /// reference) or of a cross-tolerance class ([target] its id) for
  /// [consumer], computed once per sources; null until they are read.
  StatsToleranceViewProvider._({
    required StatsToleranceViewFamily super.from,
    required ({String target, bool isClass, String? consumer}) super.argument,
  }) : super(
         retry: null,
         name: r'statsToleranceViewProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$statsToleranceViewHash();

  @override
  String toString() {
    return r'statsToleranceViewProvider'
        ''
        '$argument';
  }

  @$internal
  @override
  $ProviderElement<ToleranceView?> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  ToleranceView? create(Ref ref) {
    final argument =
        this.argument as ({String target, bool isClass, String? consumer});
    return statsToleranceView(
      ref,
      target: argument.target,
      isClass: argument.isClass,
      consumer: argument.consumer,
    );
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ToleranceView? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ToleranceView?>(value),
    );
  }

  @override
  bool operator ==(Object other) {
    return other is StatsToleranceViewProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$statsToleranceViewHash() =>
    r'8214654159bbb25206d2daca26e6590cefa849a8';

/// The tolerance view of a substance ([isClass] false, [target] its
/// reference) or of a cross-tolerance class ([target] its id) for
/// [consumer], computed once per sources; null until they are read.

final class StatsToleranceViewFamily extends $Family
    with
        $FunctionalFamilyOverride<
          ToleranceView?,
          ({String target, bool isClass, String? consumer})
        > {
  StatsToleranceViewFamily._()
    : super(
        retry: null,
        name: r'statsToleranceViewProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// The tolerance view of a substance ([isClass] false, [target] its
  /// reference) or of a cross-tolerance class ([target] its id) for
  /// [consumer], computed once per sources; null until they are read.

  StatsToleranceViewProvider call({
    required String target,
    required bool isClass,
    String? consumer,
  }) => StatsToleranceViewProvider._(
    argument: (target: target, isClass: isClass, consumer: consumer),
    from: this,
  );

  @override
  String toString() => r'statsToleranceViewProvider';
}
