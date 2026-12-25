// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/features/settings/application/settings_providers.dart';
import 'package:zadrya/features/surfaces/data/live_display_port.dart';

import '../../journal/presentation/journal_list_test_support.dart';
import '../../settings/settings_test_support.dart' show storeSetting;
import '../application/provider_updates.dart';
import '../data/fake_live_display.dart';

/// The question about the live display
/// (docs/adr/0062-live-display.md, "The answer").
void main() {
  late AppDatabase db;
  late FakeLiveDisplay display;

  setUp(() {
    db = calendarDatabase();
    display = FakeLiveDisplay();
  });

  const title = 'Show the active experience on the Lock Screen?';
  const withNames = 'With substance names';
  const withoutNames = 'Without substance names';

  Future<void> addDose() async {
    final id = await addListExperience(db, 1, sortAt: '2026-12-01T10:00:00Z');
    await addListIngestion(db, id, 'MDMA', '2026-12-01T10:00:00Z');
  }

  Future<void> open(WidgetTester tester, {LiveDisplayPort? port}) =>
      pumpJournal(
        tester,
        db,
        overrides: [liveDisplayPortProvider.overrideWithValue(port ?? display)],
      );

  Future<Map<String, String>> stored() async => {
    for (final row in await db.select(db.settings).get())
      if (row.key != SettingKey.liveDisplayRecord.name) row.key: row.value,
  };

  Future<void> answer(WidgetTester tester, String label) async {
    await tester.ensureVisible(find.text(label));
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
  }

  group('the question', () {
    testWidgets('is not asked where no live display is possible, which is '
        'every platform for now', (tester) async {
      await addDose();
      await pumpJournal(tester, db);
      expect(find.byType(Card), findsWidgets);
      expect(find.text(title), findsNothing);
    });

    testWidgets('waits for the first dose', (tester) async {
      await open(tester);
      expect(find.text(title), findsNothing);
      await addDose();
      await tester.pumpAndSettle();
      expect(find.text(title), findsOneWidget);
    });

    testWidgets('does not count a planned dose, nor one of someone else', (
      tester,
    ) async {
      final id = await addListExperience(db, 1, sortAt: '2026-12-01T10:00:00Z');
      await addListIngestion(
        db,
        id,
        'MDMA',
        '2026-12-01T10:00:00Z',
        planned: true,
      );
      await addListIngestion(db, id, 'Caffeine', '2026-12-01T10:00:00Z');
      await (db.update(db.ingestions)
            ..where((i) => i.substanceRef.equals('Caffeine')))
          .write(const IngestionsCompanion(consumerName: Value('Sam')));
      await open(tester);
      expect(find.text(title), findsNothing);
    });

    testWidgets('with names stores the wish and leaves the names alone', (
      tester,
    ) async {
      await addDose();
      await open(tester);
      await answer(tester, withNames);
      expect(await stored(), {'liveDisplay.wanted': 'true'});
      expect(find.text(title), findsNothing);
    });

    testWidgets('without names hides them everywhere outside the app', (
      tester,
    ) async {
      await addDose();
      await open(tester);
      expect(find.textContaining('also hidden in widgets'), findsOneWidget);
      await answer(tester, withoutNames);
      expect(await stored(), {
        'liveDisplay.wanted': 'true',
        'privacy.hideSubstanceNames': 'true',
      });
      expect(find.text(title), findsNothing);
    });

    testWidgets('not at all is an answer too', (tester) async {
      await addDose();
      await open(tester);
      await answer(tester, 'Not at all');
      expect(await stored(), {'liveDisplay.wanted': 'false'});
      expect(find.text(title), findsNothing);
      expect(display.calls, isNot(contains('start')));
    });

    for (final (locale, answers, note) in [
      (
        const Locale('en', 'US'),
        [withNames, withoutNames, 'Not at all'],
        'If you choose "Without substance names", they are also hidden in '
            'widgets and in every other notification.',
      ),
      (
        const Locale('es', 'ES'),
        [
          'Con nombres de sustancias',
          'Sin nombres de sustancias',
          'No mostrarla',
        ],
        'Si eliges «Sin nombres de sustancias», también se ocultan en los '
            'widgets y en todas las demás notificaciones.',
      ),
    ]) {
      testWidgets('gives a screen reader the consequence first, then answers '
          'of equal weight (${locale.languageCode})', (tester) async {
        final handle = tester.ensureSemantics();
        await addDose();
        await pumpJournal(
          tester,
          db,
          locale: locale,
          overrides: [liveDisplayPortProvider.overrideWithValue(display)],
        );
        final read = tester.semantics
            .simulatedAccessibilityTraversal()
            .map((node) => node.label)
            .toList();
        final from = read.indexWhere((label) => label.endsWith(note));
        expect(from, isNonNegative);
        expect(read.sublist(from + 1, from + 4), answers);
        for (final label in answers) {
          expect(
            tester.getSemantics(find.text(label)),
            matchesSemantics(
              label: label,
              isButton: true,
              isFocusable: true,
              hasEnabledState: true,
              isEnabled: true,
              hasTapAction: true,
              hasFocusAction: true,
            ),
          );
        }
        final sizes = {
          for (final button in tester.widgetList<OutlinedButton>(
            find.byType(OutlinedButton),
          ))
            tester.getSize(find.byWidget(button)),
        };
        expect(sizes, hasLength(1));
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        handle.dispose();
      });
    }

    testWidgets('does not offer names that Settings hides', (tester) async {
      await addDose();
      await storeSetting(db, 'privacy.hideSubstanceNames', 'true');
      await open(tester);
      expect(find.text(title), findsOneWidget);
      expect(find.text(withNames), findsNothing);
      expect(find.textContaining('hidden in Settings'), findsOneWidget);
      await answer(tester, withoutNames);
      expect((await stored())['privacy.hideSubstanceNames'], 'true');
    });

    for (final value in ['true', 'false', '"yes"']) {
      testWidgets('is not asked again over a stored $value', (tester) async {
        await addDose();
        await storeSetting(db, 'liveDisplay.wanted', value);
        await open(tester);
        expect(find.text(title), findsNothing);
      });
    }

    testWidgets('stays, and says so, when the answer cannot be saved', (
      tester,
    ) async {
      await addDose();
      await open(tester);
      await hideTable(db, 'setting');
      await answer(tester, withoutNames);
      expect(
        find.text('The setting could not be saved. Nothing was changed.'),
        findsOneWidget,
      );
      expect(find.text(title), findsOneWidget);
      await showTable(db, 'setting');
      expect(await stored(), isEmpty);
    });

    testWidgets('makes room for a search', (tester) async {
      await addDose();
      await open(tester);
      await tester.enterText(find.byType(TextField), 'mdma');
      await tester.pumpAndSettle();
      expect(find.text(title), findsNothing);
    });
  });
}
