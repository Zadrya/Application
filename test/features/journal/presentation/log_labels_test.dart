// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/features/journal/presentation/log_labels.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

void main() {
  final en = lookupAppLocalizations(const Locale('en'));
  final es = lookupAppLocalizations(const Locale('es'));

  group('formatDose', () {
    test('shows the shortest round trip, never the binary expansion', () {
      expect(formatDose(en, 150.2), '150.2');
      expect(formatDose(en, 0.1 + 0.2), '0.3');
    });

    test('drops a trailing zero fraction', () {
      expect(formatDose(en, 120), '120');
      expect(formatDose(en, 75.0), '75');
    });

    test('uses the locale decimal separator', () {
      expect(formatDose(es, 0.25), '0,25');
    });
  });
}
