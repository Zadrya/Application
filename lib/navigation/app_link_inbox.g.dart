// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'app_link_inbox.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The way into the app for a widget, a notification or a Live Activity
/// (docs/adr/0056-deep-links.md): the native side gives the text of an
/// [AppLink] to [receive], and nothing else.
///
/// The state is the one link that waits to be opened, or null. It waits only
/// in memory while the app starts, and the tabs open it (`AppLinkOnTabs`). It
/// is dropped as soon as the launch goes anywhere but to the tabs, and when
/// the app goes to the background, so that it never opens long after the tap.
/// `ZadryaApp` listens to it for the whole run, so no state of the launch is
/// missed.

@ProviderFor(AppLinkInbox)
final appLinkInboxProvider = AppLinkInboxProvider._();

/// The way into the app for a widget, a notification or a Live Activity
/// (docs/adr/0056-deep-links.md): the native side gives the text of an
/// [AppLink] to [receive], and nothing else.
///
/// The state is the one link that waits to be opened, or null. It waits only
/// in memory while the app starts, and the tabs open it (`AppLinkOnTabs`). It
/// is dropped as soon as the launch goes anywhere but to the tabs, and when
/// the app goes to the background, so that it never opens long after the tap.
/// `ZadryaApp` listens to it for the whole run, so no state of the launch is
/// missed.
final class AppLinkInboxProvider
    extends $NotifierProvider<AppLinkInbox, AppLink?> {
  /// The way into the app for a widget, a notification or a Live Activity
  /// (docs/adr/0056-deep-links.md): the native side gives the text of an
  /// [AppLink] to [receive], and nothing else.
  ///
  /// The state is the one link that waits to be opened, or null. It waits only
  /// in memory while the app starts, and the tabs open it (`AppLinkOnTabs`). It
  /// is dropped as soon as the launch goes anywhere but to the tabs, and when
  /// the app goes to the background, so that it never opens long after the tap.
  /// `ZadryaApp` listens to it for the whole run, so no state of the launch is
  /// missed.
  AppLinkInboxProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'appLinkInboxProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$appLinkInboxHash();

  @$internal
  @override
  AppLinkInbox create() => AppLinkInbox();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(AppLink? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<AppLink?>(value),
    );
  }
}

String _$appLinkInboxHash() => r'76d8353a4313aa68b071295b310562b8e8084eb1';

/// The way into the app for a widget, a notification or a Live Activity
/// (docs/adr/0056-deep-links.md): the native side gives the text of an
/// [AppLink] to [receive], and nothing else.
///
/// The state is the one link that waits to be opened, or null. It waits only
/// in memory while the app starts, and the tabs open it (`AppLinkOnTabs`). It
/// is dropped as soon as the launch goes anywhere but to the tabs, and when
/// the app goes to the background, so that it never opens long after the tap.
/// `ZadryaApp` listens to it for the whole run, so no state of the launch is
/// missed.

abstract class _$AppLinkInbox extends $Notifier<AppLink?> {
  AppLink? build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<AppLink?, AppLink?>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<AppLink?, AppLink?>,
              AppLink?,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
