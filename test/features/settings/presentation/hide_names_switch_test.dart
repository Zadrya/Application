// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:drift/drift.dart' show TableUpdate;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/core/platform/notification_history.dart';
import 'package:zadrya/features/settings/application/settings_providers.dart';
import 'package:zadrya/features/settings/presentation/settings_screen.dart';
import 'package:zadrya/features/surfaces/application/name_visibility_provider.dart';

import '../../journal/data/journal_test_support.dart';
import '../settings_test_support.dart';

const key = 'privacy.hideSubstanceNames';

Finder switchTile([String title = 'Hide substance names']) =>
    find.widgetWithText(SwitchListTile, title);

Finder inTile(String text) =>
    find.descendant(of: switchTile(), matching: find.textContaining(text));

/// A database provider that throws, as `appDatabaseProvider` does until the
/// launch is ready.
final closedDatabase = Provider<AppDatabase>(
  (ref) => throw StateError('closed'),
);

/// Opens Settings and scrolls to the switch.
Future<void> openSwitch(
  WidgetTester tester,
  AppDatabase db, {
  Locale locale = const Locale('en', 'US'),
  double textScale = 1,
  Finder? tile,
  List<Override> overrides = const [],
}) async {
  await pumpAppWithDatabase(
    tester,
    db: db,
    locale: locale,
    textScale: textScale,
    overrides: overrides,
  );
  GoRouter.of(tester.element(find.byType(NavigationBar))).go('/settings');
  await tester.pumpAndSettle();
  await tester.scrollUntilVisible(
    tile ?? switchTile(),
    200,
    scrollable: find
        .descendant(
          of: find.byType(SettingsScreen),
          matching: find.byType(Scrollable),
        )
        .first,
  );
  await tester.ensureVisible(tile ?? switchTile());
  await tester.pumpAndSettle();
}

Future<void> tapSwitch(WidgetTester tester) async {
  await tester.tap(
    find.descendant(of: switchTile(), matching: find.byType(Switch)),
  );
  await tester.pumpAndSettle();
}

bool isOn(WidgetTester tester) =>
    tester.widget<SwitchListTile>(switchTile()).value;

Future<String?> stored(WidgetTester tester, AppDatabase db) =>
    tester.runAsync<String?>(
      () async => (await (db.select(
        db.settings,
      )..where((s) => s.key.equals(key))).getSingleOrNull())?.value,
    );

/// What widgets and notifications are told, next to what the switch shows.
bool namesVisible(WidgetTester tester) {
  final subscription = ProviderScope.containerOf(
    tester.element(find.byType(SettingsScreen)),
  ).listen(substanceNamesVisibleProvider, (_, _) {});
  addTearDown(subscription.close);
  return subscription.read();
}

void main() {
  late AppDatabase db;

  setUp(() => db = openTestDatabase());
  tearDown(() => db.close());

  appTest('off by default, in its own section, and a tap stores the choice', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await openSwitch(tester, db);

    final heading = find.text('Lock Screen visibility', skipOffstage: false);
    await tester.ensureVisible(heading);
    await tester.pumpAndSettle();
    expect(
      tester.getSemantics(heading),
      matchesSemantics(label: 'Lock Screen visibility', isHeader: true),
    );
    expect(isOn(tester), isFalse);
    expect(namesVisible(tester), isTrue);
    expect(await stored(tester, db), isNull);

    await tapSwitch(tester);
    expect(await stored(tester, db), 'true');
    expect(isOn(tester), isTrue);
    expect(namesVisible(tester), isFalse);
    // The name, what it does and its state are read together.
    expect(
      tester.getSemantics(switchTile()),
      isSemantics(
        label:
            'Hide substance names\n'
            'Anything Zadrya shows on the Lock Screen or in widgets, '
            'notifications and Live Activities can name substances. While '
            'this is on, it never does, nor does it show a title, route, '
            'dose, person or color that could give them away.',
        hasToggledState: true,
        isToggled: true,
        hasEnabledState: true,
        isEnabled: true,
        hasTapAction: true,
      ),
    );

    await tapSwitch(tester);
    expect(await stored(tester, db), 'false');
    expect(isOn(tester), isFalse);
    expect(namesVisible(tester), isTrue);
    semantics.dispose();
  });

  appTest('names hidden by an import are shown as hidden', (tester) async {
    await tester.runAsync(() => storeSetting(db, key, 'true'));
    await openSwitch(tester, db);
    expect(isOn(tester), isTrue);
  });

  appTest('while the setting loads, also again, the names are shown as '
      'hidden and the switch waits', (tester) async {
    var reads = StreamController<SettingRead<bool>>();
    addTearDown(() => reads.close());
    await openSwitch(
      tester,
      db,
      overrides: [
        hideSubstanceNamesSettingProvider.overrideWith((ref) => reads.stream),
      ],
    );

    void expectWaiting() {
      expect(isOn(tester), isTrue);
      expect(tester.widget<SwitchListTile>(switchTile()).onChanged, isNull);
      expect(namesVisible(tester), isFalse);
      expect(inTile('could not be'), findsNothing);
    }

    Future<void> read() async {
      reads.add(const SettingRead(false, SettingSource.absent));
      await tester.pumpAndSettle();
      expect(isOn(tester), isFalse);
      expect(tester.widget<SwitchListTile>(switchTile()).onChanged, isNotNull);
      expect(namesVisible(tester), isTrue);
    }

    expectWaiting();
    await read();

    // A reload keeps the old value, which may no longer hold.
    unawaited(reads.close());
    reads = StreamController<SettingRead<bool>>();
    ProviderScope.containerOf(tester.element(find.byType(SettingsScreen)))
        .invalidate(hideSubstanceNamesSettingProvider);
    await tester.pumpAndSettle();
    expectWaiting();
    await read();
  });

  appTest('a tap that comes before the switch shows a reload writes '
      'nothing', (tester) async {
    await openSwitch(tester, db);
    // Without telling the stream: only the reload can find it.
    await tester.runAsync(
      () => db.customStatement(
        'INSERT INTO setting ("key", value) VALUES (?, ?)',
        [key, '"yes"'],
      ),
    );
    ProviderScope.containerOf(tester.element(find.byType(SettingsScreen)))
        .invalidate(hideSubstanceNamesSettingProvider);
    await tapSwitch(tester);

    expect(
      find.text('The setting could not be saved. Nothing was changed.'),
      findsOneWidget,
    );
    expect(await stored(tester, db), '"yes"');
  });

  appTest('an invalid value shows the names as hidden, says so, and is '
      'replaced only by a choice', (tester) async {
    await tester.runAsync(() => storeSetting(db, key, '"yes"'));
    await openSwitch(tester, db);

    expect(isOn(tester), isTrue);
    expect(namesVisible(tester), isFalse);
    expect(
      inTile('substance names are hidden until you turn this off'),
      findsOneWidget,
    );
    // The general note would say that the default is in use.
    expect(inTile('the default is in use'), findsNothing);
    expect(await stored(tester, db), '"yes"');

    await tapSwitch(tester);
    expect(await stored(tester, db), 'false');
    expect(isOn(tester), isFalse);
    expect(namesVisible(tester), isTrue);
    expect(inTile('could not be understood'), findsNothing);
  });

  appTest('a read failure after a good read shows the names as hidden and '
      'blocks the change', (tester) async {
    await tester.runAsync(() => storeSetting(db, key, 'false'));
    await openSwitch(tester, db);
    expect(isOn(tester), isFalse);

    await tester.runAsync(() async {
      await db.customStatement('DROP TABLE setting');
      db.notifyUpdates({TableUpdate.onTable(db.settings)});
    });
    await tester.pumpAndSettle();

    expect(isOn(tester), isTrue);
    expect(namesVisible(tester), isFalse);
    expect(tester.widget<SwitchListTile>(switchTile()).onChanged, isNull);
    expect(inTile('so substance names are hidden'), findsOneWidget);
    expect(inTile('the default is in use'), findsNothing);
  });

  appTest('after a read error the names stay hidden through every failed '
      'retry, until one succeeds', (tester) async {
    await tester.runAsync(() => storeSetting(db, key, 'false'));
    await openSwitch(tester, db);
    expect(isOn(tester), isFalse);
    final visible = <bool>[];
    final reads = <AsyncValue<SettingRead<bool>>>[];
    final container = ProviderScope.containerOf(
      tester.element(find.byType(SettingsScreen)),
    );
    final subscriptions = [
      container.listen(
        substanceNamesVisibleProvider,
        (_, value) => visible.add(value),
      ),
      container.listen(
        hideSubstanceNamesSettingProvider,
        (_, value) => reads.add(value),
      ),
    ];
    addTearDown(() {
      for (final subscription in subscriptions) {
        subscription.close();
      }
    });

    final create = (await tester.runAsync(
      () async =>
          (await db
                  .customSelect(
                    "SELECT sql FROM sqlite_master WHERE name = 'setting'",
                  )
                  .getSingle())
              .read<String>('sql'),
    ))!;
    await tester.runAsync(() async {
      await db.customStatement('DROP TABLE setting');
      db.notifyUpdates({TableUpdate.onTable(db.settings)});
    });
    await tester.pump();
    // Riverpod reads again after 200, 400 and 800 ms: all of them fail.
    for (var elapsed = 0; elapsed < 2000; elapsed += 50) {
      await tester.pump(const Duration(milliseconds: 50));
      expect(isOn(tester), isTrue, reason: 'after $elapsed ms');
      expect(tester.widget<SwitchListTile>(switchTile()).onChanged, isNull);
      expect(inTile('This setting could not be read'), findsOneWidget);
    }
    expect(visible, [false]);
    expect(reads.length, greaterThan(3), reason: 'it was read again');
    expect(reads.every((read) => read.hasError), isTrue);

    await tester.runAsync(() async {
      // Without telling the stream, so that only a retry can find it.
      await db.customStatement(create);
      await db.customStatement(
        'INSERT INTO setting ("key", value) VALUES (?, ?)',
        [key, 'false'],
      );
    });
    // The next read comes within 6.4 s, the longest delay.
    for (var i = 0; i < 70; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(isOn(tester), isFalse);
    expect(tester.widget<SwitchListTile>(switchTile()).onChanged, isNotNull);
    expect(inTile('This setting could not be read'), findsNothing);
    expect(visible, [false, true]);
  });

  appTest('without an open database the names are shown as hidden, and the '
      'switch says so', (tester) async {
    await openSwitch(
      tester,
      db,
      overrides: [
        settingsRepositoryProvider.overrideWith(
          (ref) => SettingsRepository(ref.watch(closedDatabase)),
        ),
      ],
    );
    expect(isOn(tester), isTrue);
    expect(tester.widget<SwitchListTile>(switchTile()).onChanged, isNull);
    expect(namesVisible(tester), isFalse);
    expect(inTile('so substance names are hidden'), findsOneWidget);
  });

  appTest('a failed write is reported and changes nothing', (tester) async {
    await openSwitch(tester, db);
    await tester.runAsync(() => db.customStatement('DROP TABLE setting'));
    await tapSwitch(tester);
    expect(
      find.text('The setting could not be saved. Nothing was changed.'),
      findsOneWidget,
    );
    expect(isOn(tester), isFalse);
  });

  appTest('a read error in Spanish, at 200 % text', (tester) async {
    await tester.runAsync(() => db.customStatement('DROP TABLE setting'));
    final spanish = switchTile('Ocultar los nombres de las sustancias');
    await openSwitch(
      tester,
      db,
      locale: const Locale('es', 'ES'),
      textScale: 2,
      tile: spanish,
    );
    expect(tester.takeException(), isNull);
    expect(tester.widget<SwitchListTile>(spanish).value, isTrue);
    expect(
      find.descendant(
        of: spanish,
        matching: find.text(
          'No se pudo leer este ajuste, así que los nombres de las sustancias '
          'se ocultan y ahora no se puede cambiar. No se ha modificado nada.',
        ),
      ),
      findsOneWidget,
    );
  });

  for (final (locale, title, text) in [
    (
      const Locale('en', 'US'),
      'Hide substance names',
      'Android 11 can keep past notifications in its notification history',
    ),
    (
      const Locale('es', 'ES'),
      'Ocultar los nombres de las sustancias',
      'Android 11 puede guardar las notificaciones pasadas en su historial',
    ),
  ]) {
    appTest('only where no app can clear the notification history, says so '
        '(${locale.languageCode})', (tester) async {
      for (final stays in [true, false]) {
        await openSwitch(
          tester,
          db,
          locale: locale,
          tile: switchTile(title),
          overrides: [
            notificationHistoryStaysProvider.overrideWith((ref) async => stays),
          ],
        );
        expect(
          find.textContaining(text, skipOffstage: false),
          stays ? findsOneWidget : findsNothing,
        );
        await tester.pumpWidget(const SizedBox());
      }
    });
  }

  appTest('in Spanish, at 200 % text', (tester) async {
    await openSwitch(
      tester,
      db,
      locale: const Locale('es', 'ES'),
      textScale: 2,
      tile: switchTile('Ocultar los nombres de las sustancias'),
    );
    expect(tester.takeException(), isNull);
    expect(
      find.text('Visibilidad en la pantalla de bloqueo', skipOffstage: false),
      findsOneWidget,
    );
  });
}
