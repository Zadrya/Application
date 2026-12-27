// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'time_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The source of the current time; tests override it with a [FixedClock].

@ProviderFor(clock)
final clockProvider = ClockProvider._();

/// The source of the current time; tests override it with a [FixedClock].

final class ClockProvider extends $FunctionalProvider<Clock, Clock, Clock>
    with $Provider<Clock> {
  /// The source of the current time; tests override it with a [FixedClock].
  ClockProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'clockProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$clockHash();

  @$internal
  @override
  $ProviderElement<Clock> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  Clock create(Ref ref) {
    return clock(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(Clock value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<Clock>(value),
    );
  }
}

String _$clockHash() => r'55214d6539f7396a3ae1aa23b06eea79fdac0ebe';

/// The current instant, read now and again every [currentTimeTick] while a
/// screen that shows "now" is open; those screens also invalidate it when the
/// app resumes.

@ProviderFor(currentTime)
final currentTimeProvider = CurrentTimeProvider._();

/// The current instant, read now and again every [currentTimeTick] while a
/// screen that shows "now" is open; those screens also invalidate it when the
/// app resumes.

final class CurrentTimeProvider
    extends
        $FunctionalProvider<AsyncValue<DateTime>, DateTime, Stream<DateTime>>
    with $FutureModifier<DateTime>, $StreamProvider<DateTime> {
  /// The current instant, read now and again every [currentTimeTick] while a
  /// screen that shows "now" is open; those screens also invalidate it when the
  /// app resumes.
  CurrentTimeProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'currentTimeProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$currentTimeHash();

  @$internal
  @override
  $StreamProviderElement<DateTime> $createElement($ProviderPointer pointer) =>
      $StreamProviderElement(pointer);

  @override
  Stream<DateTime> create(Ref ref) {
    return currentTime(ref);
  }
}

String _$currentTimeHash() => r'5f046db4e973772c927c6f19d6253b7e4fd42df2';

/// Reads the device's IANA zone; tests override it.

@ProviderFor(deviceTimeZone)
final deviceTimeZoneProvider = DeviceTimeZoneProvider._();

/// Reads the device's IANA zone; tests override it.

final class DeviceTimeZoneProvider
    extends $FunctionalProvider<DeviceTimeZone, DeviceTimeZone, DeviceTimeZone>
    with $Provider<DeviceTimeZone> {
  /// Reads the device's IANA zone; tests override it.
  DeviceTimeZoneProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'deviceTimeZoneProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$deviceTimeZoneHash();

  @$internal
  @override
  $ProviderElement<DeviceTimeZone> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  DeviceTimeZone create(Ref ref) {
    return deviceTimeZone(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(DeviceTimeZone value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<DeviceTimeZone>(value),
    );
  }
}

String _$deviceTimeZoneHash() => r'bfa7a33a9038ee588692238903b6bde4506cb962';

/// The device's zone, read when first watched; the logging screen
/// invalidates it to read the zone again (after the user travels, for
/// example).

@ProviderFor(currentDeviceZone)
final currentDeviceZoneProvider = CurrentDeviceZoneProvider._();

/// The device's zone, read when first watched; the logging screen
/// invalidates it to read the zone again (after the user travels, for
/// example).

final class CurrentDeviceZoneProvider
    extends
        $FunctionalProvider<
          AsyncValue<DeviceZone>,
          DeviceZone,
          FutureOr<DeviceZone>
        >
    with $FutureModifier<DeviceZone>, $FutureProvider<DeviceZone> {
  /// The device's zone, read when first watched; the logging screen
  /// invalidates it to read the zone again (after the user travels, for
  /// example).
  CurrentDeviceZoneProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'currentDeviceZoneProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$currentDeviceZoneHash();

  @$internal
  @override
  $FutureProviderElement<DeviceZone> $createElement($ProviderPointer pointer) =>
      $FutureProviderElement(pointer);

  @override
  FutureOr<DeviceZone> create(Ref ref) {
    return currentDeviceZone(ref);
  }
}

String _$currentDeviceZoneHash() => r'b9e1986232321933a484ad9005ff0f11196bb2b4';
