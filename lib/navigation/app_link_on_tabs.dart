// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:zadrya/core/domain/app_link.dart';
import 'package:zadrya/features/onboarding/application/launch_controller.dart';
import 'package:zadrya/navigation/app_link_inbox.dart';
import 'package:zadrya/navigation/routes.dart';

/// Opens the link that waits in [appLinkInboxProvider] over the tabs, [child]
/// (docs/adr/0056-deep-links.md, "Over what is on screen").
///
/// The place is pushed on the tab that is shown, so everything below it stays
/// as it was and Back returns to it. While something covers the tabs (a
/// password screen, the wipe, a dialog) the link waits until it closes.
class AppLinkOnTabs extends ConsumerStatefulWidget {
  /// Creates the widget around [child].
  const new({required this.child, super.key});

  /// What it wraps: the tabs.
  final Widget child;

  @override
  ConsumerState<AppLinkOnTabs> createState() => _AppLinkOnTabsState();
}

class _AppLinkOnTabsState extends ConsumerState<AppLinkOnTabs> {
  ModalRoute<Object?>? _tabs;

  bool get _uncovered => _tabs?.isCurrent ?? false;

  @override
  void initState() {
    super.initState();
    ref.listenManual(appLinkInboxProvider, (_, link) {
      if (link != null) _openAfterFrame();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Called when the tabs first appear, and each time something covers them
    // or stops covering them.
    _tabs = ModalRoute.of(context);
    if (_uncovered) _openAfterFrame();
  }

  /// After a frame, since what closes over the tabs may open the next screen
  /// at once: the time picker follows the date picker.
  void _openAfterFrame() {
    WidgetsBinding.instance
      ..addPostFrameCallback((_) => _open())
      ..ensureVisualUpdate();
  }

  void _open() {
    if (!mounted ||
        !_uncovered ||
        ref.read(launchControllerProvider) is! LaunchReady) {
      return;
    }
    final link = ref.read(appLinkInboxProvider.notifier).take();
    if (link == null) return;
    final location = switch (link) {
      ExperienceLink(:final experienceId) => ExperienceRoute(
        id: experienceId,
      ).location,
      LogIngestionLink() => const LogIngestionRoute().location,
    };
    final router = GoRouter.of(context);
    // Already there, maybe with something typed: a second one would hide it.
    final top = router.routerDelegate.currentConfiguration.last;
    if (top.matchedLocation == location) return;
    unawaited(router.push<void>(location));
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
