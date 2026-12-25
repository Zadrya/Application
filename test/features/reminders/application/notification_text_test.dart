// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:ui' show Locale;

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/features/reminders/application/notification_text.dart';
import 'package:zadrya/features/reminders/domain/reminder.dart';
import 'package:zadrya/features/reminders/domain/reminder_planner.dart';
import 'package:zadrya/features/settings/application/settings_providers.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

/// The text of the notifications (docs/adr/0055-notification-delivery.md).
void main() {
  const name = 'Caffeine';

  NotificationRequest request(
    ReminderKind kind, {
    String? named = name,
    bool isEstimate = false,
    ClockTime? clock = (hour: 22, minute: 5),
  }) => NotificationRequest(
    PlannedNotification(
      at: DateTime.utc(2026, 12, 23),
      kind: kind,
      reminderId: 'r',
      substanceRef: name,
      isEstimate: isEstimate,
    ),
    name: named,
    clock: kind == ReminderKind.planned ? clock : null,
  );

  for (final language in ['en', 'es']) {
    group(language, () {
      final strings = lookupAppLocalizations(Locale(language));

      /// The whole text of [request].
      String all(NotificationRequest request, {required bool namesVisible}) {
        final text = notificationText(
          request,
          strings,
          namesVisible: namesVisible,
        );
        return '${text.title}\n${text.body}';
      }

      test(
        'names the substance or the label only while names may be shown',
        () {
          for (final kind in ReminderKind.values) {
            final visible = notificationText(
              request(kind),
              strings,
              namesVisible: true,
            );
            final isNamed = kind != ReminderKind.hydration;
            expect(visible.body.contains(name), isNamed, reason: kind.name);
            expect(visible.isNeutral, isFalse, reason: kind.name);
            expect(visible.title, isNot(contains(name)));

            final hidden = notificationText(
              request(kind),
              strings,
              namesVisible: false,
            );
            expect('$hidden', isNot(contains(name)), reason: kind.name);
            expect(hidden.isNeutral, isTrue, reason: kind.name);
          }
        },
      );

      test('hidden, every kind reads the same, hydration too', () {
        final texts = {
          for (final kind in ReminderKind.values)
            for (final isEstimate in [false, true])
              all(request(kind, isEstimate: isEstimate), namesVisible: false),
        };
        expect(texts, hasLength(1));
      });

      test('says that the time of an estimate is approximate', () {
        final approximate = RegExp('approximate|aproximada');
        for (final isEstimate in [false, true]) {
          expect(
            all(
              request(ReminderKind.redose, isEstimate: isEstimate),
              namesVisible: true,
            ).contains(approximate),
            isEstimate,
          );
        }
      });

      test('without a name to show the text is the neutral one', () {
        for (final empty in [null, '', '  ']) {
          expect(
            all(
              request(ReminderKind.supplement, named: empty),
              namesVisible: true,
            ),
            all(request(ReminderKind.supplement), namesVisible: false),
          );
        }
      });

      test('never says or implies that a dose is safe, nor calls it '
          'consumption', () {
        final forbidden = RegExp(
          r'\b(safe\w*|segur\w*|can take|redos\w*|puedes|consum\w*)\b',
          caseSensitive: false,
        );
        for (final kind in ReminderKind.values) {
          for (final isEstimate in [false, true]) {
            for (final namesVisible in [false, true]) {
              expect(
                all(
                  request(kind, isEstimate: isEstimate),
                  namesVisible: namesVisible,
                ),
                isNot(matches(forbidden)),
              );
            }
          }
        }
      });
    });
  }

  for (final (language, use24Hours, clock, text) in [
    ('en', false, (hour: 22, minute: 5), '10:05 PM'),
    ('en', false, (hour: 0, minute: 0), '12:00 AM'),
    ('en', false, (hour: 12, minute: 30), '12:30 PM'),
    ('en', false, (hour: 9, minute: 5), '9:05 AM'),
    ('en', true, (hour: 9, minute: 5), '09:05'),
    ('es', false, (hour: 22, minute: 5), '22:05'),
    ('es', true, (hour: 9, minute: 5), '9:05'),
  ]) {
    test('says the time of a planned dose as the journal does: $text in '
        '$language', () {
      final notification = notificationText(
        request(ReminderKind.planned, clock: clock),
        lookupAppLocalizations(Locale(language)),
        namesVisible: true,
        use24Hours: use24Hours,
      );
      expect(notification.body, contains(RegExp('[ (]$text[.)]')));
    });
  }

  test('a planned dose was planned: it is not "time to" take it', () {
    for (final (language, planned, forbidden) in [
      ('en', 'You planned', RegExp(r'\btime (to|for)\b|\btake\b')),
      ('es', 'Planeaste', RegExp(r'\b(hora|tomar|toma(te|la))\b')),
    ]) {
      final body = notificationText(
        request(ReminderKind.planned),
        lookupAppLocalizations(Locale(language)),
        namesVisible: true,
      ).body;
      expect(body, startsWith(planned));
      expect(body, isNot(matches(forbidden)));
    }
  });

  test('speaks the language of the app, not only of the device', () {
    String of(LanguagePreference? preference, List<Locale> device) =>
        notificationStrings(preference, device).localeName;
    const german = [Locale('de'), Locale('es', 'MX')];
    expect(of(LanguagePreference.en, german), 'en');
    expect(of(LanguagePreference.es, const [Locale('en')]), 'es');
    expect(of(LanguagePreference.system, german), 'es');
    expect(of(null, const [Locale('de')]), 'en');
  });
}
