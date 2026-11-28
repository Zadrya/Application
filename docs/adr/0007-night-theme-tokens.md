# 7. Night theme tokens: derived colors and contrast

- Status: accepted
- Date: 2026-11-28

## Context

The spec ("Identity", visual direction A "Night") names ten colors: a dark palette (background, two surfaces, text, secondary text, gold and blue accents) and a light palette (background, ink, ochre accent). A Material `ColorScheme` needs about thirty roles, and the spec also asks for AA contrast everywhere ("Non-functional requirements", Accessibility). Three spec colors cannot carry text everywhere a Material component would put it:

| Spec color | Problem (WCAG 2.2 ratios) |
| --- | --- |
| Ochre `#A8742A` | 3.49:1 on the light background; white on it is 4.04:1 and ink on it 4.22:1. As the light theme's primary color, every text button and every filled button label would fail AA. |
| Blue `#4C7DFF` | As text, 5.09:1 on the background and 4.56:1 on `#141B3A`, but 3.98:1 on `#1C2550`. White on it is 3.69:1. |
| Light palette | No secondary text, surfaces, error or border colors. |

## Decision

- The ten spec values are kept unchanged in `NightPalette` and used wherever they pass: background, surfaces, text, secondary text, gold as the dark primary, blue as the dark secondary (a fill under `#0B1026` text, 5.09:1), background and ink of the light theme. A test pins them.
- **Light primary**: `ochreText` `#7A5218`, the spec ochre darkened at the same hue until it reaches AA as text on every light surface (4.63:1 on the darkest) and under white text (6.89:1). The spec ochre stays available as the light accent for graphics and large shapes, where 3:1 applies (3.49:1 on the background).
- **Blue as text**: never on surfaces. The blue accent is used for fills and graphics only, which need 3:1 (3.98:1 or more on every dark surface). The light theme uses `#2F4FB8`, a darker blue, under white text (7.16:1).
- **Derived roles**: surface containers one step below and above the spec surfaces, tonal containers for gold, blue and ochre, borders that reach 3:1 on every surface, and Material's baseline error colors (the light one darkened to `#A8171A` to reach AA on the darkest light surface). Each value has a comment in `lib/core/theme/night_palette.dart`.
- The theme follows the system brightness until Settings adds a theme choice (Phase 4).
- `test/core/theme/contrast_test.dart` lists every text and background pair the themes use (body, secondary, primary and error text on every surface role, each on-role on its role, the inverse pair) and requires 4.5:1, and 3:1 for borders and accents on every surface.

## Consequences

- The light theme's buttons and links are a darker brown than the spec ochre. If the owner prefers the spec ochre itself as a fill, its labels would need large or bold text (3:1), which Material buttons do not use.
- A new color role or a component that puts text on a new background must add its pair to the contrast test.
