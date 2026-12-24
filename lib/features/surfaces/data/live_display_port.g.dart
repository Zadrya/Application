// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'live_display_port.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The app's [LiveDisplayPort]; tests override it.

@ProviderFor(liveDisplayPort)
final liveDisplayPortProvider = LiveDisplayPortProvider._();

/// The app's [LiveDisplayPort]; tests override it.

final class LiveDisplayPortProvider
    extends
        $FunctionalProvider<LiveDisplayPort, LiveDisplayPort, LiveDisplayPort>
    with $Provider<LiveDisplayPort> {
  /// The app's [LiveDisplayPort]; tests override it.
  LiveDisplayPortProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'liveDisplayPortProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$liveDisplayPortHash();

  @$internal
  @override
  $ProviderElement<LiveDisplayPort> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  LiveDisplayPort create(Ref ref) {
    return liveDisplayPort(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(LiveDisplayPort value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<LiveDisplayPort>(value),
    );
  }
}

String _$liveDisplayPortHash() => r'65949d3ec7f968557fc48cddfab9d465e9067672';
