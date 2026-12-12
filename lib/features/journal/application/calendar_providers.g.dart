// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'calendar_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The calendar's ingestions. Fails when the journal cannot be read, so the
/// screen never shows an empty month for a read that failed; a dataset that
/// cannot be read only shortens activity, and says so. A companions list
/// that cannot be read never hides the month: the filter then lists the
/// spellings of the calendar's own rows (docs/adr/0038-consumer-names.md).

@ProviderFor(calendarSource)
final calendarSourceProvider = CalendarSourceProvider._();

/// The calendar's ingestions. Fails when the journal cannot be read, so the
/// screen never shows an empty month for a read that failed; a dataset that
/// cannot be read only shortens activity, and says so. A companions list
/// that cannot be read never hides the month: the filter then lists the
/// spellings of the calendar's own rows (docs/adr/0038-consumer-names.md).

final class CalendarSourceProvider
    extends
        $FunctionalProvider<
          AsyncValue<CalendarSource>,
          CalendarSource,
          FutureOr<CalendarSource>
        >
    with $FutureModifier<CalendarSource>, $FutureProvider<CalendarSource> {
  /// The calendar's ingestions. Fails when the journal cannot be read, so the
  /// screen never shows an empty month for a read that failed; a dataset that
  /// cannot be read only shortens activity, and says so. A companions list
  /// that cannot be read never hides the month: the filter then lists the
  /// spellings of the calendar's own rows (docs/adr/0038-consumer-names.md).
  CalendarSourceProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'calendarSourceProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$calendarSourceHash();

  @$internal
  @override
  $FutureProviderElement<CalendarSource> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<CalendarSource> create(Ref ref) {
    return calendarSource(ref);
  }
}

String _$calendarSourceHash() => r'a87cd3f9ac8183a630693e0cb9fc34a3fb21aba8';

/// The grid of one month, computed once per month, week start and filter,
/// not in `build` (docs/SPEC.md, Non-functional requirements: 120 Hz). It
/// is synchronous over a loaded [calendarSource] (the screen watches it
/// only then), so a new page never shows a loading frame; the screen keeps
/// the neighbouring months built, which computes them before a swipe.
/// Throws when the source is not loaded.

@ProviderFor(calendarMonthGrid)
final calendarMonthGridProvider = CalendarMonthGridFamily._();

/// The grid of one month, computed once per month, week start and filter,
/// not in `build` (docs/SPEC.md, Non-functional requirements: 120 Hz). It
/// is synchronous over a loaded [calendarSource] (the screen watches it
/// only then), so a new page never shows a loading frame; the screen keeps
/// the neighbouring months built, which computes them before a swipe.
/// Throws when the source is not loaded.

final class CalendarMonthGridProvider
    extends $FunctionalProvider<CalendarMonth, CalendarMonth, CalendarMonth>
    with $Provider<CalendarMonth> {
  /// The grid of one month, computed once per month, week start and filter,
  /// not in `build` (docs/SPEC.md, Non-functional requirements: 120 Hz). It
  /// is synchronous over a loaded [calendarSource] (the screen watches it
  /// only then), so a new page never shows a loading frame; the screen keeps
  /// the neighbouring months built, which computes them before a swipe.
  /// Throws when the source is not loaded.
  CalendarMonthGridProvider._({
    required CalendarMonthGridFamily super.from,
    required ({int year, int month, int firstWeekday, CalendarFilter filter})
    super.argument,
  }) : super(
         retry: null,
         name: r'calendarMonthGridProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$calendarMonthGridHash();

  @override
  String toString() {
    return r'calendarMonthGridProvider'
        ''
        '$argument';
  }

  @$internal
  @override
  $ProviderElement<CalendarMonth> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  CalendarMonth create(Ref ref) {
    final argument =
        this.argument
            as ({int year, int month, int firstWeekday, CalendarFilter filter});
    return calendarMonthGrid(
      ref,
      year: argument.year,
      month: argument.month,
      firstWeekday: argument.firstWeekday,
      filter: argument.filter,
    );
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(CalendarMonth value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<CalendarMonth>(value),
    );
  }

  @override
  bool operator ==(Object other) {
    return other is CalendarMonthGridProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$calendarMonthGridHash() => r'e7e0fb49c4505dcbac3051463e97fee8d9b21c10';

/// The grid of one month, computed once per month, week start and filter,
/// not in `build` (docs/SPEC.md, Non-functional requirements: 120 Hz). It
/// is synchronous over a loaded [calendarSource] (the screen watches it
/// only then), so a new page never shows a loading frame; the screen keeps
/// the neighbouring months built, which computes them before a swipe.
/// Throws when the source is not loaded.

final class CalendarMonthGridFamily extends $Family
    with
        $FunctionalFamilyOverride<
          CalendarMonth,
          ({int year, int month, int firstWeekday, CalendarFilter filter})
        > {
  CalendarMonthGridFamily._()
    : super(
        retry: null,
        name: r'calendarMonthGridProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// The grid of one month, computed once per month, week start and filter,
  /// not in `build` (docs/SPEC.md, Non-functional requirements: 120 Hz). It
  /// is synchronous over a loaded [calendarSource] (the screen watches it
  /// only then), so a new page never shows a loading frame; the screen keeps
  /// the neighbouring months built, which computes them before a swipe.
  /// Throws when the source is not loaded.

  CalendarMonthGridProvider call({
    required int year,
    required int month,
    required int firstWeekday,
    required CalendarFilter filter,
  }) => CalendarMonthGridProvider._(
    argument: (
      year: year,
      month: month,
      firstWeekday: firstWeekday,
      filter: filter,
    ),
    from: this,
  );

  @override
  String toString() => r'calendarMonthGridProvider';
}

/// Today's date in the device's zone, as midnight UTC of that date (the
/// form of `CalendarDay.date`). Until the zone is read, when the channel
/// could only give its UTC fallback (`DeviceZone.isFallback`), or when the
/// time zone database does not know the zone, the system's local time gives
/// the date: the fallback is not the device's zone, and the calendar never
/// waits on the platform channel.

@ProviderFor(calendarToday)
final calendarTodayProvider = CalendarTodayProvider._();

/// Today's date in the device's zone, as midnight UTC of that date (the
/// form of `CalendarDay.date`). Until the zone is read, when the channel
/// could only give its UTC fallback (`DeviceZone.isFallback`), or when the
/// time zone database does not know the zone, the system's local time gives
/// the date: the fallback is not the device's zone, and the calendar never
/// waits on the platform channel.

final class CalendarTodayProvider
    extends $FunctionalProvider<DateTime, DateTime, DateTime>
    with $Provider<DateTime> {
  /// Today's date in the device's zone, as midnight UTC of that date (the
  /// form of `CalendarDay.date`). Until the zone is read, when the channel
  /// could only give its UTC fallback (`DeviceZone.isFallback`), or when the
  /// time zone database does not know the zone, the system's local time gives
  /// the date: the fallback is not the device's zone, and the calendar never
  /// waits on the platform channel.
  CalendarTodayProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'calendarTodayProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$calendarTodayHash();

  @$internal
  @override
  $ProviderElement<DateTime> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  DateTime create(Ref ref) {
    return calendarToday(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(DateTime value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<DateTime>(value),
    );
  }
}

String _$calendarTodayHash() => r'edcd0efdaa18fe5e542c891d73c69b108b4a9a99';

/// The experiences by id, for the day sheet's titles.

@ProviderFor(calendarExperiences)
final calendarExperiencesProvider = CalendarExperiencesProvider._();

/// The experiences by id, for the day sheet's titles.

final class CalendarExperiencesProvider
    extends
        $FunctionalProvider<
          AsyncValue<CalendarLookup<Experience>>,
          CalendarLookup<Experience>,
          FutureOr<CalendarLookup<Experience>>
        >
    with
        $FutureModifier<CalendarLookup<Experience>>,
        $FutureProvider<CalendarLookup<Experience>> {
  /// The experiences by id, for the day sheet's titles.
  CalendarExperiencesProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'calendarExperiencesProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$calendarExperiencesHash();

  @$internal
  @override
  $FutureProviderElement<CalendarLookup<Experience>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<CalendarLookup<Experience>> create(Ref ref) {
    return calendarExperiences(ref);
  }
}

String _$calendarExperiencesHash() =>
    r'aecb406611dc8b3038eb69bd701230c7ef715007';

/// The names of the custom substances by id. A name that cannot be read is
/// named as unavailable, and the screen says so.

@ProviderFor(calendarCustomNames)
final calendarCustomNamesProvider = CalendarCustomNamesProvider._();

/// The names of the custom substances by id. A name that cannot be read is
/// named as unavailable, and the screen says so.

final class CalendarCustomNamesProvider
    extends
        $FunctionalProvider<
          AsyncValue<CalendarLookup<String>>,
          CalendarLookup<String>,
          FutureOr<CalendarLookup<String>>
        >
    with
        $FutureModifier<CalendarLookup<String>>,
        $FutureProvider<CalendarLookup<String>> {
  /// The names of the custom substances by id. A name that cannot be read is
  /// named as unavailable, and the screen says so.
  CalendarCustomNamesProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'calendarCustomNamesProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$calendarCustomNamesHash();

  @$internal
  @override
  $FutureProviderElement<CalendarLookup<String>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<CalendarLookup<String>> create(Ref ref) {
    return calendarCustomNames(ref);
  }
}

String _$calendarCustomNamesHash() =>
    r'cdb7a65c35ad6467940cd3ab9ce0fccded2759b1';
