// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'notification_taps.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Gives the link of a tapped notification to the [AppLinkInbox], in a
/// running app and in one that the tap started
/// (docs/adr/0055-notification-delivery.md, Taps). `ZadryaApp` starts it, once
/// per process. Without it a tap still opens the app.

@ProviderFor(notificationTaps)
final notificationTapsProvider = NotificationTapsProvider._();

/// Gives the link of a tapped notification to the [AppLinkInbox], in a
/// running app and in one that the tap started
/// (docs/adr/0055-notification-delivery.md, Taps). `ZadryaApp` starts it, once
/// per process. Without it a tap still opens the app.

final class NotificationTapsProvider
    extends $FunctionalProvider<AsyncValue<void>, void, FutureOr<void>>
    with $FutureModifier<void>, $FutureProvider<void> {
  /// Gives the link of a tapped notification to the [AppLinkInbox], in a
  /// running app and in one that the tap started
  /// (docs/adr/0055-notification-delivery.md, Taps). `ZadryaApp` starts it, once
  /// per process. Without it a tap still opens the app.
  NotificationTapsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'notificationTapsProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$notificationTapsHash();

  @$internal
  @override
  $FutureProviderElement<void> $createElement($ProviderPointer pointer) =>
      $FutureProviderElement(pointer);

  @override
  FutureOr<void> create(Ref ref) {
    return notificationTaps(ref);
  }
}

String _$notificationTapsHash() => r'd045a923260056335de5eca7c10ea756279507ce';
