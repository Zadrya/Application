// SPDX-License-Identifier: GPL-3.0-or-later

@Tags(['golden'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';
import 'package:zadrya/navigation/app_shell.dart';

import '../../../../core/platform/fake_local_notifications.dart';
import '../../../../goldens.dart';
import '../../../journal/data/journal_test_support.dart';
import '../../../settings/settings_test_support.dart';
import '../reminders_test_support.dart';

/// The reminders screen as a new user sees it, and with everything it can say:
/// notifications refused, names hidden and a reminder that cannot be read. In
/// English and Spanish, dark and light, at 100 % and 200 % text, on a surface
/// tall enough for the whole screen.
void main() {
  late AppDatabase db;

  setUp(() => db = openTestDatabase());
  tearDown(() => db.close());

  for (final (screen, height100, height200) in [
    ('reminders', 1100.0, 3000.0),
    ('reminders_trouble', 1400.0, 3900.0),
  ]) {
    for (final brightness in Brightness.values) {
      for (final locale in AppLocalizations.supportedLocales) {
        for (final scale in [1.0, 2.0]) {
          final name =
              '${screen}_${brightness.name}_${locale.languageCode}_'
              '${scale == 1 ? '100' : '200'}';
          appTest(name, (tester) async {
            setGoldenSurface(
              tester,
              height: scale == 1 ? height100 : height200,
            );
            final system = FakeLocalNotifications();
            if (screen == 'reminders_trouble') {
              system.allowed = false;
              await insertReminder(tester, db, 1, 'redose', enabled: true);
              await insertReminder(tester, db, 2, 'redose', params: '[]');
              await tester.runAsync(
                () => storeSetting(db, 'privacy.hideSubstanceNames', 'true'),
              );
            }
            await openReminders(
              tester,
              db,
              system,
              locale: locale,
              brightness: brightness,
              textScale: scale,
            );
            expect(tester.takeException(), isNull);
            for (final position
                in tester
                    .stateList<ScrollableState>(find.byType(Scrollable))
                    .map((s) => s.position)
                    .where((p) => p.axis == Axis.vertical)) {
              expect(
                position.maxScrollExtent,
                0,
                reason: 'the surface shows the whole screen',
              );
            }
            await expectLater(
              find.byType(AppShell),
              matchesGoldenFile('$name.png'),
            );
          });
        }
      }
    }
  }
}
