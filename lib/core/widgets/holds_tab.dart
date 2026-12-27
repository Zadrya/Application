// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:material_ui/material_ui.dart';

/// A page that a tap on its own tab does not close: a form or a running
/// import would be lost to a slip next to the bar, while Back is asked for.
mixin HoldsTab<T extends StatefulWidget> on State<T> {
  static final _open = <HoldsTab>{};

  /// Whether such a page is open in [navigator], also below another page.
  static bool isHeld(NavigatorState navigator) => _open.any(
    (page) => page.holdsTab && Navigator.maybeOf(page.context) == navigator,
  );

  /// Whether there is something to lose now.
  @protected
  bool get holdsTab => true;

  @override
  void initState() {
    super.initState();
    _open.add(this);
  }

  @override
  void dispose() {
    _open.remove(this);
    super.dispose();
  }
}
