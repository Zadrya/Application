// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/domain/substance_colors.dart';

/// How the stored color [argb] of a substance looks in the theme of [scheme]
/// (docs/adr/0066-substance-colors.md): the palette has a value for each, and
/// one that came with another app's file is drawn as it is.
Color substanceColorOn(ColorScheme scheme, int argb) {
  final color = SubstanceColor.of(argb);
  if (color == null) return Color(argb).withAlpha(0xFF);
  return Color(
    scheme.brightness == Brightness.light ? color.onLightArgb : color.argb,
  );
}

/// The dot of a substance: its stored color inside a ring of the theme's
/// outline color, which reaches 3:1 on every surface whatever the color is.
/// Without a color it is only the ring: grey would say a class. It says
/// nothing to a screen reader: the name next to it does.
class SubstanceDot extends StatelessWidget {
  /// Creates the dot of the stored color [argb].
  const new(this.argb, {this.size = 10, super.key});

  /// The stored color, null when there is none.
  final int? argb;

  /// The diameter.
  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: switch (argb) {
          final argb? => substanceColorOn(scheme, argb),
          null => null,
        },
        shape: BoxShape.circle,
        border: Border.all(color: scheme.outline),
      ),
    );
  }
}
