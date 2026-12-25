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
/// one. `ReminderScheduler` gives it a plan each time the launch becomes
/// ready: until then nothing is written or removed.
///
/// A call that is not answered in time is given up, and the next run starts.
/// It can still have its effect, so the plan in use is written again when it
/// answers, and nothing counts as done before.
///
/// The state is how the last plan ended, or null without one:
/// [NotificationOutcome.failed] and [NotificationOutcome.unknown] mean that
/// reminders may not come as planned.

@ProviderFor(NotificationGateway)
final notificationGatewayProvider = NotificationGatewayProvider._();

/// The only way from a plan to the system's notifications, and back
/// (docs/adr/0055-notification-delivery.md).
///
/// Its runs never overlap, and the last plan wins: a run that is no longer
/// the last one stops before its next notification. It follows the setting
/// that hides names: once they are hidden, nothing pending or shown holds
/// one. `ReminderScheduler` gives it a plan each time the launch becomes
/// ready: until then nothing is written or removed.
///
/// A call that is not answered in time is given up, and the next run starts.
/// It can still have its effect, so the plan in use is written again when it
/// answers, and nothing counts as done before.
///
/// The state is how the last plan ended, or null without one:
/// [NotificationOutcome.failed] and [NotificationOutcome.unknown] mean that
/// reminders may not come as planned.
final class NotificationGatewayProvider
    extends $NotifierProvider<NotificationGateway, NotificationOutcome?> {
  /// The only way from a plan to the system's notifications, and back
  /// (docs/adr/0055-notification-delivery.md).
  ///
  /// Its runs never overlap, and the last plan wins: a run that is no longer
  /// the last one stops before its next notification. It follows the setting
  /// that hides names: once they are hidden, nothing pending or shown holds
  /// one. `ReminderScheduler` gives it a plan each time the launch becomes
  /// ready: until then nothing is written or removed.
  ///
  /// A call that is not answered in time is given up, and the next run starts.
  /// It can still have its effect, so the plan in use is written again when it
  /// answers, and nothing counts as done before.
  ///
  /// The state is how the last plan ended, or null without one:
  /// [NotificationOutcome.failed] and [NotificationOutcome.unknown] mean that
  /// reminders may not come as planned.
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
  Override overrideWithValue(NotificationOutcome? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<NotificationOutcome?>(value),
    );
  }
}

String _$notificationGatewayHash() =>
    r'be0667a2e73d2352790ca731d32b210b9109f652';

/// The only way from a plan to the system's notifications, and back
/// (docs/adr/0055-notification-delivery.md).
///
/// Its runs never overlap, and the last plan wins: a run that is no longer
/// the last one stops before its next notification. It follows the setting
/// that hides names: once they are hidden, nothing pending or shown holds
/// one. `ReminderScheduler` gives it a plan each time the launch becomes
/// ready: until then nothing is written or removed.
///
/// A call that is not answered in time is given up, and the next run starts.
/// It can still have its effect, so the plan in use is written again when it
/// answers, and nothing counts as done before.
///
/// The state is how the last plan ended, or null without one:
/// [NotificationOutcome.failed] and [NotificationOutcome.unknown] mean that
/// reminders may not come as planned.

abstract class _$NotificationGateway extends $Notifier<NotificationOutcome?> {
  NotificationOutcome? build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<NotificationOutcome?, NotificationOutcome?>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<NotificationOutcome?, NotificationOutcome?>,
              NotificationOutcome?,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
