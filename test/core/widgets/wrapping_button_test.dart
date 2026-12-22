// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/widgets/wrapping_button.dart';

void main() {
  const label = 'See what replacing everything would do';
  void onPressed() {}
  for (final (name, button) in [
    ('filled', WrappingButton(label, onPressed: onPressed)),
    ('outlined', WrappingButton.outlined(label, onPressed: onPressed)),
    (
      'with an icon',
      WrappingButton(label, onPressed: onPressed, icon: Icons.swap_horiz),
    ),
  ]) {
    testWidgets('a long label at 200 % is centered and off the border: $name', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(2)),
            child: Center(child: SizedBox(width: 288, child: button)),
          ),
        ),
      );
      final text = find.text(label);
      final inside = tester.getRect(text);
      final outside = tester.getRect(
        find.descendant(
          of: find.byType(WrappingButton),
          matching: find.byType(Material),
        ),
      );
      expect(inside.height, greaterThan(60), reason: 'several lines');
      expect(tester.widget<Text>(text).textAlign, TextAlign.center);
      expect(inside.top - outside.top, greaterThanOrEqualTo(8));
      expect(outside.bottom - inside.bottom, greaterThanOrEqualTo(8));
      expect(inside.left - outside.left, greaterThanOrEqualTo(24));
      expect(outside.right - inside.right, greaterThanOrEqualTo(24));
    });
  }
}
