// SPDX-License-Identifier: GPL-3.0-or-later

@Tags(['golden'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/features/reminders/presentation/reminders_screen.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';
import 'package:zadrya/navigation/app_shell.dart';

import '../../../../core/platform/fake_local_notifications.dart';
import '../../../../goldens.dart';
import '../../../journal/data/journal_test_support.dart';
import '../../../settings/settings_test_support.dart';
import '../reminders_test_support.dart';

/// The reminders screen as a new user sees it, and with everything it can say:
/// notifications refused, names hidden and a reminder that cannot be read; and
/// the forms of a supplement and of a frequency rule, new with what is missing
/// told and of a stored one. In English and Spanish, dark and light, at 100 %
/// and 200 % text, on a surface tall enough for the whole screen.
void main() {
  late AppDatabase db;

  setUp(() => db = openTestDatabase());
  tearDown(() => db.close());

  for (final (screen, height100, height200) in [
    ('reminders', 1680.0, 4770.0),
    ('reminders_trouble', 2190.0, 6020.0),
    ('supplement_new', 800.0, 1200.0),
    ('supplement_edit', 800.0, 1200.0),
    ('frequency_new', 800.0, 1400.0),
    ('frequency_edit', 800.0, 1700.0),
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
            if (screen == 'reminders_trouble' || screen == 'supplement_edit') {
              await insertReminder(
                tester,
                db,
                3,
                'supplement',
                enabled: true,
                schedule: '{"minuteOfDay": 540}',
                params: '{"label": "Magnesium"}',
              );
            }
            if (screen == 'reminders_trouble' || screen == 'frequency_edit') {
              await insertReminder(
                tester,
                db,
                4,
                'frequency',
                enabled: true,
                params: '{"substanceRef": "MDMA", "uses": 2, "windowDays": 30}',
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
            final l10n = AppLocalizations.of(
              tester.element(find.byType(RemindersScreen)),
            );
            if (screen == 'supplement_new') {
              await tapShown(tester, find.text(l10n.remindersSupplementAdd));
              // With what is missing told.
              await tapShown(tester, find.text(l10n.remindersSaveOn));
            } else if (screen == 'frequency_new') {
              await tapShown(tester, find.text(l10n.remindersFrequencyAdd));
              await tapShown(tester, find.text(l10n.remindersSaveOn));
            } else if (screen != 'reminders' && screen != 'reminders_trouble') {
              await tapShown(tester, find.byIcon(Icons.edit_outlined));
            }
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
