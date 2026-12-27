// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/domain/substance_colors.dart';
import 'package:zadrya/core/theme/app_theme.dart';
import 'package:zadrya/core/theme/night_palette.dart';
import 'package:zadrya/core/widgets/substance_dot.dart';

/// WCAG 2.2 contrast ratio between two opaque colors.
double contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final lighter = la > lb ? la : lb;
  final darker = la > lb ? lb : la;
  return (lighter + 0.05) / (darker + 0.05);
}

/// AA for normal text (1.4.3).
const textMinimum = 4.5;

/// AA for graphics and the boundaries of controls (1.4.11).
const graphicsMinimum = 3.0;

typedef Pair = ({String name, Color foreground, Color background});

/// Every surface a screen or a component can paint text on.
Map<String, Color> surfaces(ColorScheme s) => {
  'surface': s.surface,
  'surfaceDim': s.surfaceDim,
  'surfaceBright': s.surfaceBright,
  'surfaceContainerLowest': s.surfaceContainerLowest,
  'surfaceContainerLow': s.surfaceContainerLow,
  'surfaceContainer': s.surfaceContainer,
  'surfaceContainerHigh': s.surfaceContainerHigh,
  'surfaceContainerHighest': s.surfaceContainerHighest,
};

/// Every text and background pair the themes use.
///
/// Text on surfaces: onSurface (body text), onSurfaceVariant (secondary text),
/// primary (text buttons, links, selected labels) and error (field errors).
/// Text on fills: each on* role on its role, and the inverse pair of snack
/// bars, with inversePrimary as their action label.
List<Pair> textPairs(ColorScheme s) => [
  for (final MapEntry(key: name, value: background) in surfaces(s).entries) ...[
    (
      name: 'onSurface on $name',
      foreground: s.onSurface,
      background: background,
    ),
    (
      name: 'onSurfaceVariant on $name',
      foreground: s.onSurfaceVariant,
      background: background,
    ),
    (name: 'primary on $name', foreground: s.primary, background: background),
    (name: 'error on $name', foreground: s.error, background: background),
  ],
  (name: 'onPrimary', foreground: s.onPrimary, background: s.primary),
  (
    name: 'onPrimaryContainer',
    foreground: s.onPrimaryContainer,
    background: s.primaryContainer,
  ),
  (name: 'onSecondary', foreground: s.onSecondary, background: s.secondary),
  (
    name: 'onSecondaryContainer',
    foreground: s.onSecondaryContainer,
    background: s.secondaryContainer,
  ),
  (name: 'onTertiary', foreground: s.onTertiary, background: s.tertiary),
  (
    name: 'onTertiaryContainer',
    foreground: s.onTertiaryContainer,
    background: s.tertiaryContainer,
  ),
  (name: 'onError', foreground: s.onError, background: s.error),
  (
    name: 'onErrorContainer',
    foreground: s.onErrorContainer,
    background: s.errorContainer,
  ),
  (
    name: 'onInverseSurface',
    foreground: s.onInverseSurface,
    background: s.inverseSurface,
  ),
  (
    name: 'inversePrimary on inverseSurface',
    foreground: s.inversePrimary,
    background: s.inverseSurface,
  ),
];

/// Graphics: borders of controls and the accents used as fills or strokes.
List<Pair> graphicsPairs(ColorScheme s) => [
  for (final MapEntry(key: name, value: background) in surfaces(s).entries) ...[
    (name: 'outline on $name', foreground: s.outline, background: background),
    (
      name: 'secondary on $name',
      foreground: s.secondary,
      background: background,
    ),
  ],
];

void expectPairs(List<Pair> pairs, double minimum) {
  for (final pair in pairs) {
    final ratio = contrast(pair.foreground, pair.background);
    expect(
      ratio,
      greaterThanOrEqualTo(minimum),
      reason: '${pair.name}: ${ratio.toStringAsFixed(2)}:1 < $minimum:1',
    );
  }
}

void main() {
  test('contrast() matches the WCAG reference values', () {
    expect(contrast(NightPalette.black, NightPalette.white), closeTo(21, 1e-9));
    expect(contrast(NightPalette.white, NightPalette.white), closeTo(1, 1e-9));
    // #767676 on white is the classic 4.54:1 boundary case.
    expect(
      contrast(const Color(0xFF767676), NightPalette.white),
      closeTo(4.54, 0.01),
    );
  });

  test('the palette keeps the spec values', () {
    // docs/SPEC.md, "Identity", visual direction A "Night".
    expect(NightPalette.night, const Color(0xFF0B1026));
    expect(NightPalette.surface1, const Color(0xFF141B3A));
    expect(NightPalette.surface2, const Color(0xFF1C2550));
    expect(NightPalette.text, const Color(0xFFECEAF4));
    expect(NightPalette.textSecondary, const Color(0xFF9AA0BF));
    expect(NightPalette.gold, const Color(0xFFD4A84A));
    expect(NightPalette.blue, const Color(0xFF4C7DFF));
    expect(NightPalette.dawn, const Color(0xFFF4EEDF));
    expect(NightPalette.ink, const Color(0xFF1A1A2E));
    expect(NightPalette.ochre, const Color(0xFFA8742A));
  });

  test('the schemes are built on the spec values', () {
    const dark = AppTheme.darkScheme;
    expect(dark.surface, NightPalette.night);
    expect(dark.surfaceContainer, NightPalette.surface1);
    expect(dark.surfaceContainerHigh, NightPalette.surface2);
    expect(dark.onSurface, NightPalette.text);
    expect(dark.onSurfaceVariant, NightPalette.textSecondary);
    expect(dark.primary, NightPalette.gold);
    expect(dark.secondary, NightPalette.blue);
    const light = AppTheme.lightScheme;
    expect(light.surface, NightPalette.dawn);
    expect(light.onSurface, NightPalette.ink);
  });

  test('the themes paint the background with the spec color', () {
    expect(AppTheme.dark.scaffoldBackgroundColor, NightPalette.night);
    expect(AppTheme.light.scaffoldBackgroundColor, NightPalette.dawn);
    expect(AppTheme.dark.brightness, Brightness.dark);
    expect(AppTheme.light.brightness, Brightness.light);
  });

  for (final (name, scheme) in [
    ('dark', AppTheme.darkScheme),
    ('light', AppTheme.lightScheme),
  ]) {
    group('$name scheme', () {
      test('every text pair reaches AA (4.5:1)', () {
        expectPairs(textPairs(scheme), textMinimum);
      });

      test('borders and the blue accent reach 3:1 on every surface', () {
        expectPairs(graphicsPairs(scheme), graphicsMinimum);
      });

      test('the stats chart marks reach 3:1 where they are drawn', () {
        // docs/adr/0033-stats-and-tolerance-screens.md: bars and the
        // dashed outline of the bar in progress on the cards, the tolerance
        // lines on the page and over the shaded uncertain spans, the edges
        // of those spans, and the "now" line.
        expectPairs([
          for (final (name, background) in [
            ('surface', scheme.surface),
            ('surfaceContainer', scheme.surfaceContainer),
            ('surfaceContainerHighest', scheme.surfaceContainerHighest),
          ]) ...[
            (
              name: 'primary on $name',
              foreground: scheme.primary,
              background: background,
            ),
            (
              name: 'secondary on $name',
              foreground: scheme.secondary,
              background: background,
            ),
            (
              name: 'onSurfaceVariant on $name',
              foreground: scheme.onSurfaceVariant,
              background: background,
            ),
          ],
          (
            name: 'outline (uncertain span edge) on surface',
            foreground: scheme.outline,
            background: scheme.surface,
          ),
          (
            name: 'outline (uncertain span edge) on surfaceContainerHighest',
            foreground: scheme.outline,
            background: scheme.surfaceContainerHighest,
          ),
        ], graphicsMinimum);
      });

      // docs/adr/0032-calendar-screen.md: the calendar's cells are drawn on
      // the page surface; intensity fills carry their count as text.
      test('the calendar cells reach AA', () {
        expectPairs([
          (
            name: 'intensity 1: onSecondaryContainer',
            foreground: scheme.onSecondaryContainer,
            background: scheme.secondaryContainer,
          ),
          (
            name: 'intensity 2: onPrimaryContainer',
            foreground: scheme.onPrimaryContainer,
            background: scheme.primaryContainer,
          ),
          (
            name: 'intensity 3 or more: onPrimary',
            foreground: scheme.onPrimary,
            background: scheme.primary,
          ),
          (
            name: 'day of another month: onSurfaceVariant on surface',
            foreground: scheme.onSurfaceVariant,
            background: scheme.surface,
          ),
        ], textMinimum);
        expectPairs([
          (
            name: 'dot ring: outline on surface',
            foreground: scheme.outline,
            background: scheme.surface,
          ),
          (
            name: 'default dot: secondary on surface',
            foreground: scheme.secondary,
            background: scheme.surface,
          ),
          (
            name: 'today ring: primary on surface',
            foreground: scheme.primary,
            background: scheme.surface,
          ),
          (
            name: 'today ring on intensity 1: onSecondaryContainer',
            foreground: scheme.onSecondaryContainer,
            background: scheme.secondaryContainer,
          ),
          (
            name: 'today ring on intensity 2: onPrimaryContainer',
            foreground: scheme.onPrimaryContainer,
            background: scheme.primaryContainer,
          ),
          (
            name: 'today ring on intensity 3 or more: onPrimary',
            foreground: scheme.onPrimary,
            background: scheme.primary,
          ),
          (
            name: 'dot ring in the day sheet: outline on surfaceContainerHigh',
            foreground: scheme.outline,
            background: scheme.surfaceContainerHigh,
          ),
        ], graphicsMinimum);
      });
    });
  }

  test(
    'the spec ochre reaches 3:1 on the light surfaces it may be drawn on',
    () {
      const light = AppTheme.lightScheme;
      expectPairs([
        for (final (name, background) in [
          ('surface', light.surface),
          ('surfaceBright', light.surfaceBright),
          ('surfaceContainerLowest', light.surfaceContainerLowest),
          ('surfaceContainerLow', light.surfaceContainerLow),
          ('surfaceContainer', light.surfaceContainer),
        ])
          (
            name: 'ochre on $name',
            foreground: NightPalette.ochre,
            background: background,
          ),
      ], graphicsMinimum);
    },
  );

  test('the spec ochre stays off the darkest light surfaces', () {
    // Documents why NightPalette.ochre excludes them: 2.90:1 and 2.72:1.
    const light = AppTheme.lightScheme;
    for (final background in [
      light.surfaceContainerHigh,
      light.surfaceContainerHighest,
      light.surfaceDim,
    ]) {
      expect(
        contrast(NightPalette.ochre, background),
        lessThan(graphicsMinimum),
      );
    }
  });

  for (final (name, scheme) in [
    ('dark', AppTheme.darkScheme),
    ('light', AppTheme.lightScheme),
  ]) {
    test(
      '$name: the timeline strokes reach 3:1 on every surface and the '
      'numbers on their badges 4.5:1 (docs/adr/0031-timeline-painter.md)',
      () {
        // TimelineStyle.of: the baseline and cursor (outline), the note markers
        // and a series without a color (onSurfaceVariant), and the now line
        // with its label (onSurface, a text pair). The colors of the series
        // are in the test of the substance colors as lines.
        expectPairs([
          for (final MapEntry(key: surface, value: background) in surfaces(
            scheme,
          ).entries)
            for (final (role, color) in [
              ('outline', scheme.outline),
              ('onSurfaceVariant', scheme.onSurfaceVariant),
            ])
              (
                name: 'timeline $role on $surface',
                foreground: color,
                background: background,
              ),
        ], graphicsMinimum);
        final onSeries = textOnSubstanceColor(scheme.onSurfaceVariant);
        expectPairs([
          (
            name: 'badge of a series without a color',
            foreground: onSeries,
            background: scheme.onSurfaceVariant,
          ),
        ], textMinimum);
        // The now line is never one of the series colors.
        expect([
          scheme.onSurfaceVariant,
          scheme.outline,
          for (final color in SubstanceColor.values)
            substanceStrokeOn(scheme, color.argb),
        ], isNot(contains(scheme.onSurface)));
        // The now line of the iOS widget has its own token.
        final now = name == 'dark'
            ? NightPalette.nowDark
            : NightPalette.nowLight;
        expectPairs([
          for (final MapEntry(key: surface, value: background) in surfaces(
            scheme,
          ).entries)
            (name: 'now on $surface', foreground: now, background: background),
        ], textMinimum);
      },
    );
  }

  test('the ring of a substance color reaches 3:1', () {
    // Not the fills: the ring keeps every color visible, one from a file too
    // (docs/adr/0066-substance-colors.md). Those of the dark theme do anyway.
    for (final theme in [AppTheme.light, AppTheme.dark]) {
      final scheme = theme.colorScheme;
      for (final surface in surfaces(scheme).entries) {
        expect(
          contrast(scheme.outline, surface.value),
          greaterThanOrEqualTo(graphicsMinimum),
          reason: '${scheme.brightness.name} ${surface.key}',
        );
        if (scheme.brightness == Brightness.light) continue;
        for (final color in SubstanceColor.values) {
          expect(
            contrast(substanceColorOn(scheme, color.argb), surface.value),
            greaterThanOrEqualTo(graphicsMinimum),
            reason: '${color.name} on ${surface.key}',
          );
        }
      }
    }
  });

  test('a substance color reaches 3:1 as a line, also on its own band, and its '
      'number 4.5:1', () {
    // The plot of the timeline is on `surface`. The others are colors of
    // PsychonautWiki Journal files, and the extremes.
    final stored = [
      for (final color in SubstanceColor.values) color.argb,
      ...[0xFFFFD60A, 0xFF0040DD, 0xFFAC8E68, 0xFF000000, 0x00FFFFFF],
      ...[NightPalette.night.toARGB32(), NightPalette.dawn.toARGB32()],
    ];
    for (final scheme in [AppTheme.lightScheme, AppTheme.darkScheme]) {
      for (final argb in stored) {
        final line = substanceStrokeOn(scheme, argb);
        final reason = '${argb.toRadixString(16)} on ${scheme.brightness.name}';
        expect(line.a, 1, reason: reason);
        expect(
          contrast(line, scheme.surface),
          greaterThanOrEqualTo(graphicsMinimum),
          reason: reason,
        );
        // The uncertainty band of its curve, which it runs in.
        expect(
          contrast(
            line,
            Color.alphaBlend(
              line.withValues(alpha: substanceBandOpacity),
              scheme.surface,
            ),
          ),
          greaterThanOrEqualTo(graphicsMinimum),
          reason: '$reason, on its own band',
        );
        expect(
          contrast(textOnSubstanceColor(line), line),
          greaterThanOrEqualTo(textMinimum),
          reason: reason,
        );
      }
      expect({
        for (final color in SubstanceColor.values)
          substanceStrokeOn(scheme, color.argb),
      }, hasLength(24));
    }
  });

  test('the gold accent reaches 3:1 on every dark surface', () {
    expectPairs([
      for (final MapEntry(key: name, value: background) in surfaces(
        AppTheme.darkScheme,
      ).entries)
        (
          name: 'gold on $name',
          foreground: NightPalette.gold,
          background: background,
        ),
    ], graphicsMinimum);
  });
}
