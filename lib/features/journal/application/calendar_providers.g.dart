// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'calendar_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The calendar's ingestions. Fails when the journal cannot be read, so the
/// screen never shows an empty month for a read that failed; a dataset that
/// cannot be read only shortens activity, and says so.

@ProviderFor(calendarSource)
final calendarSourceProvider = CalendarSourceProvider._();

/// The calendar's ingestions. Fails when the journal cannot be read, so the
/// screen never shows an empty month for a read that failed; a dataset that
/// cannot be read only shortens activity, and says so.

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
  /// cannot be read only shortens activity, and says so.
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

String _$calendarSourceHash() => r'6993c43223d656cfe6def84f52bbbfdbd2c5c572';

/// The grid of one month, computed once per month, week start and filter,
/// not in `build` (docs/SPEC.md, Non-functional requirements: 120 Hz).

@ProviderFor(calendarMonthGrid)
final calendarMonthGridProvider = CalendarMonthGridFamily._();

/// The grid of one month, computed once per month, week start and filter,
/// not in `build` (docs/SPEC.md, Non-functional requirements: 120 Hz).

final class CalendarMonthGridProvider
    extends
        $FunctionalProvider<
          AsyncValue<CalendarMonth>,
          CalendarMonth,
          FutureOr<CalendarMonth>
        >
    with $FutureModifier<CalendarMonth>, $FutureProvider<CalendarMonth> {
  /// The grid of one month, computed once per month, week start and filter,
  /// not in `build` (docs/SPEC.md, Non-functional requirements: 120 Hz).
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
  $FutureProviderElement<CalendarMonth> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<CalendarMonth> create(Ref ref) {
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

  @override
  bool operator ==(Object other) {
    return other is CalendarMonthGridProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$calendarMonthGridHash() => r'53b831e2c8f10fc23da7cca01b71270cba1b7a9e';

/// The grid of one month, computed once per month, week start and filter,
/// not in `build` (docs/SPEC.md, Non-functional requirements: 120 Hz).

final class CalendarMonthGridFamily extends $Family
    with
        $FunctionalFamilyOverride<
          FutureOr<CalendarMonth>,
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
  /// not in `build` (docs/SPEC.md, Non-functional requirements: 120 Hz).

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
          AsyncValue<Map<String, Experience>>,
          Map<String, Experience>,
          FutureOr<Map<String, Experience>>
        >
    with
        $FutureModifier<Map<String, Experience>>,
        $FutureProvider<Map<String, Experience>> {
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
  $FutureProviderElement<Map<String, Experience>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<Map<String, Experience>> create(Ref ref) {
    return calendarExperiences(ref);
  }
}

String _$calendarExperiencesHash() =>
    r'3f4a2fa57a3a219700daa347b142d3a03317fb14';

/// The names of the custom substances by id. When they cannot be read, the
/// screen names them as unknown and says so.

@ProviderFor(calendarCustomNames)
final calendarCustomNamesProvider = CalendarCustomNamesProvider._();

/// The names of the custom substances by id. When they cannot be read, the
/// screen names them as unknown and says so.

final class CalendarCustomNamesProvider
    extends
        $FunctionalProvider<
          AsyncValue<Map<String, String>>,
          Map<String, String>,
          FutureOr<Map<String, String>>
        >
    with
        $FutureModifier<Map<String, String>>,
        $FutureProvider<Map<String, String>> {
  /// The names of the custom substances by id. When they cannot be read, the
  /// screen names them as unknown and says so.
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
  $FutureProviderElement<Map<String, String>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<Map<String, String>> create(Ref ref) {
    return calendarCustomNames(ref);
  }
}

String _$calendarCustomNamesHash() =>
    r'd2af93f585f5f2acd014fa765cbaf8af05f351d4';
