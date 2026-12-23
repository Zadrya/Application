// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

/// Lets a screen leave after an await and close only itself.
///
/// By then another page can be on top of it (a link opens over whatever is
/// shown, docs/adr/0056-deep-links.md) or another tab can be shown, and a
/// plain pop would close that instead.
mixin LeaveOwnRoute<W extends StatefulWidget> on State<W> {
  bool _leaving = false;
  Object? _result;

  /// Closes this screen, with [result]: at once when it is the one shown, and
  /// never another one. Does nothing when it was already closed.
  ///
  /// Under another page, a route the navigator owns is removed at once. A page
  /// of the router cannot be removed from below, so it closes as soon as it is
  /// shown again: until then the screen must offer nothing to do twice.
  @protected
  void leaveOwnRoute([Object? result]) {
    if (!mounted || _leaving) return;
    _leaving = true;
    _result = result;
    _leave();
  }

  void _leave() {
    if (!mounted || !_leaving) return;
    // Both also make didChangeDependencies run when they change.
    final route = ModalRoute.of(context);
    final tabShown = TickerMode.valuesOf(context).enabled;
    if (route == null || !route.isActive) return;
    final shown = route.isCurrent && tabShown;
    if (shown && !_isTopOfRouter(route)) {
      // The router has a page the navigator shows only in the next frame.
      // Look again then: covered, or shown after all if that page is gone.
      WidgetsBinding.instance.addPostFrameCallback((_) => _leave());
    } else if (shown) {
      _leaving = false;
      Navigator.of(context).pop(_result);
    } else if (route.settings is! Page) {
      _leaving = false;
      Navigator.of(context).removeRoute(route, _result);
    }
  }

  /// Whether the router has nothing above [route], which can be true of the
  /// navigator alone: popping then would take the newer page away too. Always
  /// true for a route the navigator owns, since only that route goes.
  bool _isTopOfRouter(ModalRoute<Object?> route) {
    final page = route.settings;
    if (page is! Page) return true;
    final top = GoRouter.of(context).routerDelegate.currentConfiguration.last;
    return page.key == top.pageKey;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_leaving) return;
    // Not during the build that shows the screen again.
    WidgetsBinding.instance.addPostFrameCallback((_) => _leave());
  }
}
