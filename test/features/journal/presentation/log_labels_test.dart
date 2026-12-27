// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/features/backup/domain/pwj/pwj_export.dart';
import 'package:zadrya/features/journal/presentation/log_labels.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

void main() {
  test('the form offers the stomach fullness words that an import stores', () {
    expect(stomachLevels, [
      for (final level in PwjStomachFullness.values) level.storedName,
    ]);
  });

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

    test('writes very small and very large values in plain digits', () {
      expect(formatDose(en, 0.000001), '0.000001');
      expect(formatDose(en, 1e-7), '0.0000001');
      expect(formatDose(en, 1.5e-12), '0.0000000000015');
      expect(formatDose(es, 2.5e-7), '0,00000025');
      expect(formatDose(en, 1e21), '1000000000000000000000');
      expect(formatDose(en, 1.25e22), '12500000000000000000000');
      expect(formatDose(en, 123456789012345e10), '1234567890123450000000000');
    });
  });
}
