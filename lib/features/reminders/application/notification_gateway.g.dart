// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'notification_gateway.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The only way from a plan to the system's notifications, and back
/// (docs/adr/0055-notification-delivery.md).
///
/// Its runs never overlap, and the last plan wins: a run that is no longer
/// the last one stops before its next notification. It follows the setting
/// that hides names: once they are hidden, nothing pending or shown holds
/// one. The slice that schedules must read it at every start, once the launch
/// is ready: until then nothing is written or removed.

@ProviderFor(NotificationGateway)
final notificationGatewayProvider = NotificationGatewayProvider._();

/// The only way from a plan to the system's notifications, and back
/// (docs/adr/0055-notification-delivery.md).
///
/// Its runs never overlap, and the last plan wins: a run that is no longer
/// the last one stops before its next notification. It follows the setting
/// that hides names: once they are hidden, nothing pending or shown holds
/// one. The slice that schedules must read it at every start, once the launch
/// is ready: until then nothing is written or removed.
final class NotificationGatewayProvider
    extends $NotifierProvider<NotificationGateway, void> {
  /// The only way from a plan to the system's notifications, and back
  /// (docs/adr/0055-notification-delivery.md).
  ///
  /// Its runs never overlap, and the last plan wins: a run that is no longer
  /// the last one stops before its next notification. It follows the setting
  /// that hides names: once they are hidden, nothing pending or shown holds
  /// one. The slice that schedules must read it at every start, once the launch
  /// is ready: until then nothing is written or removed.
  NotificationGatewayProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'notificationGatewayProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$notificationGatewayHash();

  @$internal
  @override
  NotificationGateway create() => NotificationGateway();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(void value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<void>(value),
    );
  }
}

String _$notificationGatewayHash() =>
    r'894857117f902aaa3680ee2c951300609f5ba23d';

/// The only way from a plan to the system's notifications, and back
/// (docs/adr/0055-notification-delivery.md).
///
/// Its runs never overlap, and the last plan wins: a run that is no longer
/// the last one stops before its next notification. It follows the setting
/// that hides names: once they are hidden, nothing pending or shown holds
/// one. The slice that schedules must read it at every start, once the launch
/// is ready: until then nothing is written or removed.

abstract class _$NotificationGateway extends $Notifier<void> {
  void build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<void, void>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<void, void>,
              void,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
