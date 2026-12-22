// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter/widgets.dart';

/// Tells a screen that the user leaves it as soon as its route is popped,
/// before the exit animation, so that its work stops at once
/// (docs/adr/0045-export-flow-and-plain-json-warning.md, "While the export
/// runs").
mixin RouteLeave<W extends StatefulWidget> on State<W> {
  ModalRoute<Object?>? _route;
  bool _left = false;

  /// Whether the screen was left. It may still be drawn, until its exit
  /// animation ends.
  bool get hasLeft => _left;

  /// Called once, when the screen is left. It can be called from [dispose],
  /// so it must neither call [setState] nor change a provider at once.
  @protected
  void onLeave();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route == null || identical(route, _route)) return;
    _route = route;
    // Completes when the route is popped or removed: Back, a swipe or the
    // router. dispose() comes only after the exit animation, late enough for a
    // share sheet to open. It does not complete when the whole navigator goes,
    // such as the one of a tab when a wipe closes the tabs: dispose() covers
    // that, and the wipe stops the work in flight by itself (ADR 0043).
    unawaited(route.popped.then((_) => _leave()));
  }

  void _leave() {
    if (_left) return;
    _left = true;
    onLeave();
  }

  @override
  void dispose() {
    _leave();
    super.dispose();
  }
}
