// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:zadrya/features/onboarding/application/launch_controller.dart';

/// Tells something over the tabs that was kept while the launch had no tabs,
/// such as the outcome of a wipe or the summary of the first import.
mixin TellOnTabs<W extends ConsumerStatefulWidget> on ConsumerState<W> {
  /// Called after a frame of the tabs each time the launch gets ready: tells
  /// what there is to tell, if anything, and drops it, so that it is told once.
  @protected
  Future<void> tell();

  @override
  void initState() {
    super.initState();
    // What there is to tell is known before the start that brings the tabs
    // back. That start can be so short that the router never took the tabs
    // away, so it is not enough to look when they first appear.
    ref.listenManual(launchControllerProvider, (_, next) {
      if (next is LaunchReady) _tellAfterFrame();
    }, fireImmediately: true);
  }

  void _tellAfterFrame() {
    WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        if (mounted) unawaited(tell());
      })
      ..ensureVisualUpdate();
  }
}
