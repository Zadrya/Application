// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:material_ui/material_ui.dart';

/// The largest scale an [AppBar] gives its title: `_kMaxTitleTextScaleFactor`
/// in `app_bar.dart` of material_ui 1.12.0, which is private.
const _maxTitleTextScale = 1.34;

/// An app bar with room for a [title] of two lines, at the largest scale that
/// it gives its title: the Spanish ones are long. In whole pixels, so that the
/// lines below stay sharp.
AppBar twoLineAppBar(BuildContext context, String title) {
  final titleSize = Theme.of(context).textTheme.titleLarge!.fontSize!;
  // From the size of the title: Android scales large sizes less.
  final titleScale =
      MediaQuery.textScalerOf(context)
          .clamp(minScaleFactor: 1, maxScaleFactor: _maxTitleTextScale)
          .scale(titleSize) /
      titleSize;
  return AppBar(
    toolbarHeight: (kToolbarHeight * titleScale).ceilToDouble(),
    title: Semantics(
      header: true,
      child: Text(title, softWrap: true, maxLines: 2),
    ),
  );
}
