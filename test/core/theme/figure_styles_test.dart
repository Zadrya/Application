// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/theme/app_theme.dart';
import 'package:zadrya/core/theme/figure_styles.dart';

void main() {
  for (final (name, theme) in [
    ('dark', AppTheme.dark),
    ('light', AppTheme.light),
  ]) {
    test('the $name theme has tabular figure styles in Inter', () {
      final styles = theme.extension<FigureStyles>()!;
      for (final style in [styles.doseLarge, styles.dose, styles.time]) {
        expect(style.fontFeatures, contains(FigureStyles.tabularFigures));
        expect(style.fontFamily, appFontFamily);
      }
      expect(theme.textTheme.bodyMedium!.fontFamily, appFontFamily);
    });
  }

  test('tabular() keeps other features and never repeats tnum', () {
    const style = TextStyle(
      fontFeatures: [FontFeature.slashedZero(), FontFeature.tabularFigures()],
    );

    final features = FigureStyles.tabular(style).fontFeatures!;

    expect(features, [
      const FontFeature.slashedZero(),
      FigureStyles.tabularFigures,
    ]);
    expect(FigureStyles.tabular(null).fontFeatures, [
      FigureStyles.tabularFigures,
    ]);
  });

  test('copyWith and lerp keep the tabular figures', () {
    final styles = AppTheme.dark.extension<FigureStyles>()!;
    final other = AppTheme.light.extension<FigureStyles>()!;

    expect(styles.copyWith(), isA<FigureStyles>());
    expect(styles.copyWith(dose: other.dose).dose, other.dose);
    expect(styles.lerp(null, 0.5), same(styles));
    expect(
      styles.lerp(other, 1).time.fontFeatures,
      contains(FigureStyles.tabularFigures),
    );
  });

  testWidgets('of() reads the theme, with a fallback without the extension', (
    tester,
  ) async {
    late FigureStyles fromTheme;
    late FigureStyles fallback;
    await tester.pumpWidget(
      Theme(
        data: AppTheme.dark,
        child: Builder(
          builder: (context) {
            fromTheme = FigureStyles.of(context);
            return Theme(
              data: ThemeData(),
              child: Builder(
                builder: (context) {
                  fallback = FigureStyles.of(context);
                  return const SizedBox();
                },
              ),
            );
          },
        ),
      ),
    );

    expect(fromTheme, same(AppTheme.dark.extension<FigureStyles>()));
    expect(fallback.time.fontFeatures, contains(FigureStyles.tabularFigures));
  });

  group('with the bundled Inter (loaded by flutter_test_config.dart)', () {
    double width(String text, TextStyle style) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: style),
        textDirection: TextDirection.ltr,
      )..layout();
      addTearDown(painter.dispose);
      return painter.width;
    }

    test('proportional digits differ in width, so the font is Inter', () {
      final body = AppTheme.dark.textTheme.bodyMedium!;

      expect(width('1111', body), lessThan(width('0000', body)));
    });

    for (final (name, theme) in [
      ('dark', AppTheme.dark),
      ('light', AppTheme.light),
    ]) {
      test('every figure style gives every digit the same width ($name)', () {
        final styles = theme.extension<FigureStyles>()!;
        for (final style in [styles.doseLarge, styles.dose, styles.time]) {
          expect(width('1111', style), width('0000', style));
          expect(width('12:47', style), width('10:00', style));
        }
      });
    }
  });
}
