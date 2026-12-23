// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/widgets.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:zadrya/core/domain/app_link.dart';
import 'package:zadrya/features/onboarding/application/launch_controller.dart';

part 'app_link_inbox.g.dart';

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
@Riverpod(keepAlive: true)
class AppLinkInbox extends _$AppLinkInbox {
  @override
  AppLink? build() {
    ref.listen(launchControllerProvider, (_, launch) {
      if (!_leadsToTabs(launch)) state = null;
    });
    // Only on the way out: the tap that brings the app back gives its link
    // after this, and no start goes through it.
    final lifecycle = AppLifecycleListener(onPause: () => state = null);
    ref.onDispose(lifecycle.dispose);
    return null;
  }

  /// Takes the link written as [text], in place of one that still waits, and
  /// says whether it did. It is refused when it is not a link, and
  /// when the launch is not on its way to the tabs.
  bool receive(String text) {
    final link = AppLink.tryParse(text);
    if (link == null || !_leadsToTabs(ref.read(launchControllerProvider))) {
      return false;
    }
    state = link;
    return true;
  }

  /// The link that waits, if any, which waits no longer.
  AppLink? take() {
    final link = state;
    state = null;
    return link;
  }

  static bool _leadsToTabs(LaunchState launch) => switch (launch) {
    LaunchInitializing(step: InitializationStep.wipe) => false,
    LaunchChecking() || LaunchInitializing() || LaunchReady() => true,
    LaunchWelcome() || LaunchChoice() || LaunchFailed() => false,
  };
}
