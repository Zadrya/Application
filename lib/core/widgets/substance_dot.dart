// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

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

/// The opacity of the uncertainty band that a line runs in, in its own color.
const substanceBandOpacity = 0.18;

/// How the stored color [argb] looks as a line on the surface of [scheme],
/// where no ring helps: at least 3:1, also inside its own band
/// (docs/adr/0066-substance-colors.md, Lines). One that is not in the palette
/// moves towards the text color until it is.
Color substanceStrokeOn(ColorScheme scheme, int argb) {
  final color = SubstanceColor.of(argb);
  if (color != null) {
    return Color(
      scheme.brightness == Brightness.light
          ? color.strokeOnLightArgb
          : color.argb,
    );
  }
  final own = Color(argb).withAlpha(0xFF);
  for (var step = 0; step < 20; step++) {
    final mixed = Color.lerp(own, scheme.onSurface, step / 20)!;
    final band = Color.alphaBlend(
      mixed.withValues(alpha: substanceBandOpacity),
      scheme.surface,
    );
    if (_contrast(mixed, band) >= 3) return mixed;
  }
  return scheme.onSurface;
}

/// Black or white, whichever is easier to read on [background]: at least
/// 4.5:1 on any color.
Color textOnSubstanceColor(Color background) =>
    _contrast(Colors.white, background) >= _contrast(Colors.black, background)
    ? Colors.white
    : Colors.black;

/// The contrast ratio of WCAG 2.2 between two opaque colors.
double _contrast(Color a, Color b) {
  final (la, lb) = (a.computeLuminance(), b.computeLuminance());
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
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
