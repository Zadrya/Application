// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'notification_history.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Whether the system can keep a history of past notifications that no app can
/// delete: only Android 11 does (docs/adr/0055-notification-delivery.md, "The
/// notification history"). It does not say that the user turned it on, which
/// an app cannot know. False when the app cannot tell.

@ProviderFor(notificationHistoryStays)
final notificationHistoryStaysProvider = NotificationHistoryStaysProvider._();

/// Whether the system can keep a history of past notifications that no app can
/// delete: only Android 11 does (docs/adr/0055-notification-delivery.md, "The
/// notification history"). It does not say that the user turned it on, which
/// an app cannot know. False when the app cannot tell.

final class NotificationHistoryStaysProvider
    extends $FunctionalProvider<AsyncValue<bool>, bool, FutureOr<bool>>
    with $FutureModifier<bool>, $FutureProvider<bool> {
  /// Whether the system can keep a history of past notifications that no app can
  /// delete: only Android 11 does (docs/adr/0055-notification-delivery.md, "The
  /// notification history"). It does not say that the user turned it on, which
  /// an app cannot know. False when the app cannot tell.
  NotificationHistoryStaysProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'notificationHistoryStaysProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$notificationHistoryStaysHash();

  @$internal
  @override
  $FutureProviderElement<bool> $createElement($ProviderPointer pointer) =>
      $FutureProviderElement(pointer);

  @override
  FutureOr<bool> create(Ref ref) {
    return notificationHistoryStays(ref);
  }
}

String _$notificationHistoryStaysHash() =>
    r'0badc434e7411b6999af53bdacb9b925796702c0';
