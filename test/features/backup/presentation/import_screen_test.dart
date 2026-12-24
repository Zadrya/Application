// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/core/platform/secure_screen.dart';
import 'package:zadrya/core/time/time_zones.dart';
import 'package:zadrya/features/backup/application/import_flow.dart';
import 'package:zadrya/features/backup/domain/import_format.dart';
import 'package:zadrya/features/backup/domain/import_plan.dart';
import 'package:zadrya/features/backup/domain/plan_import.dart';
import 'package:zadrya/features/backup/domain/pwj/pwj_mapping.dart';
import 'package:zadrya/features/backup/presentation/export_screen.dart';
import 'package:zadrya/features/backup/presentation/import_labels.dart';
import 'package:zadrya/features/backup/presentation/import_password_screen.dart';
import 'package:zadrya/features/backup/presentation/import_questions.dart';
import 'package:zadrya/features/backup/presentation/import_screen.dart';
import 'package:zadrya/features/journal/domain/models/shulgin_rating.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

import '../../journal/data/journal_test_support.dart';
import '../../settings/settings_test_support.dart';
import '../fake_export.dart';
import '../fake_import_flow.dart';
import '../merge_cases.dart';

/// The import screens (UC-12; docs/adr/0050-import-flow.md, "The screens"),
/// over a flow that shows what the test says. The flow itself is in
/// application/import_flow_test.dart.
void main() {
  late AppDatabase db;
  late FakeImportFlow flow;
  late FakeSecureScreen secure;

  setUpAll(initializeTimeZoneDatabase);
  setUp(() {
    db = openTestDatabase();
    flow = FakeImportFlow();
    secure = FakeSecureScreen();
  });
  tearDown(() => db.close());

  Future<void> open(
    WidgetTester tester, {
    Locale locale = const Locale('en', 'US'),
    double textScale = 1,
  }) => openImport(
    tester,
    db: db,
    flow: flow,
    secure: secure,
    locale: locale,
    textScale: textScale,
  );

  /// Opens the import and moves it to [state].
  Future<void> openAt(WidgetTester tester, ImportFlowState state) async {
    await open(tester);
    flow.show(state);
    await passTransition(tester);
  }

  /// Everything fits on the screen, so that no finder misses what is below.
  void useTallScreen(WidgetTester tester) {
    tester.view
      ..physicalSize = const Size(400, 5000)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  String texts() => find
      .byType(Text)
      .evaluate()
      .map((e) => (e.widget as Text).data ?? '')
      .join('\n');

  /// What screen readers are told of when it appears.
  List<String> announced(WidgetTester tester) => [
    for (final region
        in find
            .byWidgetPredicate(
              (w) => w is Semantics && (w.properties.liveRegion ?? false),
              skipOffstage: false,
            )
            .evaluate())
      tester
          .widgetList<Text>(
            find.descendant(
              of: find.byWidget(region.widget),
              matching: find.byType(Text),
              skipOffstage: false,
            ),
          )
          .map((text) => text.data)
          .join(' '),
  ];

  Finder filled(String label) => find.widgetWithText(FilledButton, label);
  Finder outlined(String label) => find.widgetWithText(OutlinedButton, label);
  final cancel = outlined('Cancel');

  group('the file', () {
    appTest('is picked from the first screen', (tester) async {
      await open(tester);
      expect(find.text('Files Zadrya can read'), findsOneWidget);
      expect(secure.users, 0);
      await tap(tester, filled('Choose a file'));
      expect(flow.calls, ['pick']);
    });

    for (final (state, text) in <(ImportFlowState, String)>[
      (const ImportFlowPicking(), 'Waiting for the system'),
      (const ImportFlowReading(), 'Reading the file'),
      (const ImportFlowPlanning(ImportMode.merge), 'Comparing the file'),
      (const ImportFlowWriting(ImportMode.merge), 'Adding the file'),
      (const ImportFlowWriting(ImportMode.replace), 'Replacing your journal'),
    ]) {
      appTest('can be cancelled at "$text"', (tester) async {
        await openAt(tester, state);
        expect(find.textContaining(text), findsOneWidget);
        await tester.tap(cancel);
        await passTransition(tester);
        expect(flow.cancels, 1);
        expect(filled('Choose a file'), findsOneWidget);
        expect(
          find.text('Import cancelled. Nothing in your journal was changed.'),
          findsOneWidget,
        );
      });
    }

    appTest('says that a cancel came too late', (tester) async {
      await openAt(tester, const ImportFlowWriting(ImportMode.merge));
      flow.afterCancel = ImportFlowDone(
        ImportSummary.of(planOf(file: fileJournal)),
      );
      await tester.tap(cancel);
      await passTransition(tester);
      expect(find.textContaining('finished before'), findsOneWidget);
      expect(find.textContaining('Nothing in your journal'), findsNothing);
      expect(find.text('The file is in your journal'), findsOneWidget);
    });
  });

  group('a refusal is of the file, a failure of the device:', () {
    for (final kind in ImportRefusalKind.values) {
      appTest(kind.name, (tester) async {
        await openAt(tester, ImportFlowRefused(ImportRefusal(kind)));
        final title = switch (kind) {
          ImportRefusalKind.outOfMemory => 'The import stopped',
          // It may be the right file.
          ImportRefusalKind.wrongPassword => 'The file was not opened',
          _ => 'This file cannot be imported',
        };
        for (final other in {
          'The import stopped',
          'The file was not opened',
          'This file cannot be imported',
        }) {
          expect(
            find.text(other),
            other == title ? findsOneWidget : findsNothing,
          );
        }
        if (kind == ImportRefusalKind.outOfMemory) {
          expect(texts(), isNot(matches('damaged|not valid|incomplete')));
          expect(texts(), contains('keep it'));
        }
        expect(find.textContaining('Nothing in your journal'), findsOneWidget);
        await tap(tester, filled('Choose a file'));
        expect(flow.calls, ['pick']);
      });
    }

    for (final problem in ImportFlowProblem.values) {
      appTest(problem.name, (tester) async {
        // The last thing asked for is what is tried again.
        await openAt(tester, const ImportFlowPlanning(ImportMode.replace));
        flow.show(ImportFlowFailed(problem));
        await passTransition(tester);
        expect(find.text('The import stopped'), findsOneWidget);
        expect(find.text('This file cannot be imported'), findsNothing);
        expect(texts(), isNot(contains('damaged')));
        if (problem == ImportFlowProblem.pickerBusy) {
          expect(texts(), contains('Try again in a moment.'));
        }
        await tap(tester, filled('Try again'));
        final keeps = ImportFlowFailed(problem).keepsFile;
        expect(flow.calls, [if (keeps) 'choose replace' else 'pick']);
        expect(
          outlined('Choose another file'),
          keeps ? findsOneWidget : findsNothing,
        );
      });
    }
  });

  group('the password screen', () {
    const asking = ImportFlowPassword(attemptsLeft: 3);
    final field = find.byType(TextField);
    final submit = filled('Open the file');

    appTest('is protected for its whole life, and only then', (tester) async {
      await open(tester);
      expect(secure.users, 0);
      flow.show(asking);
      await tester.pumpAndSettle();
      expect(find.byType(ImportPasswordScreen), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);
      expect(secure.users, 1);
      expect(find.text('3 attempts left.'), findsOneWidget);

      await tester.enterText(field, 'secret words');
      await tester.pump();
      await tester.tap(submit);
      await passTransition(tester);
      expect(flow.passwords, ['secret words']);
      expect(secure.users, 1, reason: 'also while it is tried');

      flow.show(const ImportFlowPlanning(ImportMode.merge));
      await passTransition(tester);
      expect(find.byType(ImportPasswordScreen), findsNothing);
      expect(secure.users, 0);
      expect(find.textContaining('Comparing the file'), findsOneWidget);
      expect(flow.cancels, 0, reason: 'it closed by itself');
    });

    appTest('takes no empty password, and forgets each one', (tester) async {
      await openAt(tester, asking);
      expect(tester.widget<FilledButton>(submit).enabled, isFalse);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      expect(flow.passwords, isEmpty);

      await tester.enterText(field, 'secret');
      final controller = tester.widget<TextField>(field).controller!;
      await tester.testTextInput.receiveAction(TextInputAction.done);
      expect(flow.passwords, ['secret']);
      expect(controller.text, isEmpty);

      flow.show(
        const ImportFlowPassword(
          attemptsLeft: 1,
          problem: ImportPasswordProblem.notOpened,
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(field).controller!.text, isEmpty);
      expect(find.textContaining('1 attempt left.'), findsOneWidget);
      expect(find.byType(ImportPasswordScreen), findsOneWidget);
      expect(texts(), isNot(contains('secret')));
    });

    appTest('forgets what was typed when it is left', (tester) async {
      await openAt(tester, asking);
      await tester.enterText(field, 'secret');
      final controller = tester.widget<TextField>(field).controller!;
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(controller.text, isEmpty);
    });

    appTest('obscures the password, and never lets a keyboard learn it', (
      tester,
    ) async {
      await openAt(tester, asking);
      TextField input() => tester.widget<TextField>(field);
      expect(input().obscureText, isTrue);
      await tap(tester, find.text('Show password'));
      expect(input().obscureText, isFalse);
      expect(input().autocorrect, isFalse);
      expect(input().enableSuggestions, isFalse);
      expect(input().enableIMEPersonalizedLearning, isFalse);
      expect(input().smartQuotesType, SmartQuotesType.disabled);
      expect(input().smartDashesType, SmartDashesType.disabled);
    });

    for (final (problem, says, never) in [
      (ImportPasswordProblem.notOpened, 'cannot tell which', 'memory'),
      (ImportPasswordProblem.outOfMemory, 'no attempt was used', 'damaged'),
      (ImportPasswordProblem.failed, 'No attempt was used', 'damaged'),
    ]) {
      appTest('says what is true of ${problem.name}', (tester) async {
        await openAt(
          tester,
          ImportFlowPassword(attemptsLeft: 2, problem: problem),
        );
        expect(find.textContaining(says), findsOneWidget);
        expect(texts(), isNot(contains(never)));
        expect(find.text('2 attempts left.'), findsOneWidget);
      });
    }

    appTest('says so when it cannot be protected', (tester) async {
      secure.failure = const SecureScreenException(
        SecureScreenFailure.unavailable,
        'enable',
      );
      await openAt(tester, asking);
      expect(find.textContaining('could not be blocked'), findsOneWidget);
    });

    appTest('waits for its tab to be shown', (tester) async {
      await openAt(tester, const ImportFlowReading());
      final tabs = find.byType(NavigationBar);
      await tester.tap(
        find.descendant(of: tabs, matching: find.text('Guides')),
      );
      await passTransition(tester);
      flow.show(asking);
      await tester.pumpAndSettle();
      expect(find.byType(ImportPasswordScreen), findsNothing);
      expect(secure.users, 0);

      await tester.tap(
        find.descendant(of: tabs, matching: find.text('Settings')),
      );
      await tester.pumpAndSettle();
      expect(find.byType(ImportPasswordScreen), findsOneWidget);
      expect(secure.users, 1);
    });
  });

  group('the preview', () {
    appTest('shows the counts of each kind and the dates', (tester) async {
      useTallScreen(tester);
      await openAt(
        tester,
        ImportFlowPreview(planOf(device: deviceJournal, file: fileJournal)),
      );
      expect(find.textContaining('The file goes from May'), findsOneWidget);
      for (final text in [
        'Experiences',
        'Ingestions',
        'Ratings',
        'Timed notes',
        'Reminders',
        'Different here, and yours stays: 1',
        'Reminders from the file are switched off.',
      ]) {
        expect(find.text(text), findsOneWidget, reason: text);
      }
      expect(find.text('Already here: 1'), findsNWidgets(2));
      expect(find.text('Custom units'), findsNothing, reason: 'none');
      expect(find.text('About this file'), findsNothing);
      expect(find.textContaining('journal changed'), findsNothing);
      await tap(tester, filled('Import now'));
      expect(flow.confirmed, hasLength(1));
    });

    appTest('says that the settings of a Zadrya file stay out of a merge', (
      tester,
    ) async {
      useTallScreen(tester);
      final left = find.textContaining('those in the file are not brought in');
      await openAt(tester, ImportFlowPreview(planOf(file: fileJournal)));
      expect(left, findsOneWidget);
      for (final plan in [
        planOf(file: fileJournal, mode: ImportMode.replace),
        pwjPlan(),
      ]) {
        flow.show(ImportFlowPreview(plan));
        await tester.pumpAndSettle();
        expect(left, findsNothing);
      }
    });

    appTest('always says that the times are in UTC', (tester) async {
      useTallScreen(tester);
      final plan = pwjPlan(zoneIsFallback: true);
      expect(plan.fileIssues, contains(PwjIssueKind.zoneUnknown));
      await openAt(tester, ImportFlowPreview(plan));
      expect(
        find.textContaining('every dose shows its time in UTC'),
        findsOneWidget,
      );
      // About the file, not about what is added.
      expect(
        find.text(
          'Doses in the file of a substance Zadrya has no dose or duration '
          'data for: 6',
        ),
        findsOneWidget,
      );

      flow.show(ImportFlowDone(ImportSummary.of(plan)));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('every dose shows its time in UTC'),
        findsOneWidget,
      );
    });

    appTest('counts the notices and the issues, never a row for each', (
      tester,
    ) async {
      useTallScreen(tester);
      await openAt(
        tester,
        ImportFlowPreview(
          ImportPlan(
            mode: ImportMode.merge,
            counts: const {},
            notices: const {
              ImportNotice.textFilled: 3,
              ImportNotice.textAdded: 2000,
            },
            fileIssues: const {PwjIssueKind.zeroDose: 1000000},
          ),
        ),
      );
      expect(find.textContaining('yours were empty: 3'), findsOneWidget);
      expect(find.textContaining('end of your notes: 2,000'), findsOneWidget);
      expect(find.textContaining('Doses of zero'), findsOneWidget);
      expect(find.textContaining('1,000,000'), findsOneWidget);
      expect(find.text('The file has no records.'), findsOneWidget);
    });

    appTest('says that the journal changed', (tester) async {
      await openAt(
        tester,
        ImportFlowPreview(planOf(file: fileJournal), journalChanged: true),
      );
      expect(find.textContaining('the numbers here are new'), findsOneWidget);
    });

    appTest('is announced when it appears, for each mode', (tester) async {
      for (final mode in ImportMode.values) {
        await openAt(
          tester,
          ImportFlowPreview(planOf(file: fileJournal, mode: mode)),
        );
        expect(announced(tester), [contains('This is a preview')]);
        await unmountApp(tester);
        flow = FakeImportFlow();
      }
    });

    appTest('chooses between adding and replacing', (tester) async {
      await openAt(tester, ImportFlowPreview(planOf(file: fileJournal)));
      await tap(tester, find.text('Add to my journal'));
      expect(flow.calls, isEmpty, reason: 'it is chosen already');
      await tap(tester, find.text('Replace my journal'));
      expect(flow.calls, ['choose replace']);
    });
  });

  group('the questions about planned doses', () {
    final plan = planOf(device: plannedJournal, file: takenJournal);
    final ids = [for (final q in plan.plannedHereTakenInFile) q.id];
    final boxes = find.byType(CheckboxListTile);

    appTest('come before anything can be written', (tester) async {
      useTallScreen(tester);
      await openAt(tester, ImportFlowPreview(plan));
      expect(boxes, findsNWidgets(2));
      expect(filled('Import now'), findsNothing);
      expect(
        find.textContaining('that stay planned here'),
        findsNothing,
        reason: 'they are still asked about',
      );

      await tap(tester, boxes.first);
      await tap(tester, filled('Continue with these answers'));
      expect(flow.answers, [
        {ids.first},
      ]);

      final answered = planOf(
        device: plannedJournal,
        file: takenJournal,
        taken: {ids.first},
      );
      flow.show(
        ImportFlowPreview(answered, taken: {ids.first}, answered: true),
      );
      await tester.pumpAndSettle();
      expect(tester.widget<CheckboxListTile>(boxes.first).value, isTrue);
      expect(tester.widget<CheckboxListTile>(boxes.last).value, isFalse);
      expect(find.textContaining('stay planned here: 1.'), findsOneWidget);
      expect(filled('Import now'), findsOneWidget);

      // Another answer needs another preview.
      await tap(tester, boxes.last);
      expect(filled('Import now'), findsNothing);
      await tap(tester, filled('Continue with these answers'));
      expect(flow.answers.last, ids.toSet());
      expect(flow.confirmed, isEmpty);
    });

    appTest('are followed by the numbers their answers gave', (tester) async {
      // Lower than what follows the questions.
      tester.view
        ..physicalSize = const Size(400, 480)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      Json journal({required bool planned}) => {
        'experiences': [
          {
            'id': 'e1',
            'ingestions': [
              for (var i = 1; i <= 40; i++)
                {
                  'id': 'i$i',
                  'at': i * 60,
                  if (planned) 'planned': true,
                  // Questions of very different heights.
                  if (!planned && i > 20) ...{
                    'route': 'rectal',
                    'stomach': 'full',
                    'who': 'Ana',
                    'notes': 'at home',
                  },
                },
            ],
          },
        ],
      };
      final plan = planOf(
        device: journal(planned: true),
        file: journal(planned: false),
      );
      await openAt(tester, ImportFlowPreview(plan));
      final answered = find.text('The numbers below include your answers.');
      final list = find.byType(CustomScrollView);
      Rect shown() => tester.getRect(list);

      flow.show(const ImportFlowPlanning(ImportMode.merge));
      await passTransition(tester);
      flow.show(ImportFlowPreview(plan, answered: true));
      await tester.pumpAndSettle();
      expect(tester.getRect(answered).top, closeTo(shown().top, 1));
      expect(
        find.text('What the import would do').hitTestable(),
        findsOneWidget,
      );
      expect(announced(tester), ['The numbers below include your answers.']);

      // Another journal: its notice comes first.
      flow.show(ImportFlowPreview(plan, answered: true, journalChanged: true));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('the numbers here are new').hitTestable(),
        findsOneWidget,
      );
      expect(announced(tester), [contains('the numbers here are new')]);
    });

    appTest('can be answered with none', (tester) async {
      useTallScreen(tester);
      await openAt(tester, ImportFlowPreview(plan));
      await tap(tester, filled('Continue with these answers'));
      expect(flow.answers, [<String>{}]);
    });

    appTest('both name the one equal dose that is taken already', (
      tester,
    ) async {
      useTallScreen(tester);
      await openAt(tester, ImportFlowPreview(plan));
      expect(find.textContaining('count the dose twice'), findsNWidgets(2));
    });

    appTest('show every field that differs, and never say "not logged"', (
      tester,
    ) async {
      useTallScreen(tester);
      await openAt(
        tester,
        ImportFlowPreview(planOf(device: allDiffersHere, file: allDiffersFile)),
      );
      final card = find.byType(ImportQuestionCard);
      const plannedAt = 'May 1, 2026 10:00 PM (Europe/Madrid)';
      final shown = [
        for (final e
            in find
                .descendant(of: card, matching: find.byType(Text))
                .evaluate())
          // Intl puts a narrow space before AM and PM.
          (e.widget as Text).data!.replaceAll('\u202f', ' '),
      ];
      expect(shown, [
        'MDMA',
        'Planned here: 1 × Blue pill (1 pill = 80 mg), $plannedAt',
        'Time',
        'Here: $plannedAt',
        'In the file: May 2, 2026 5:45 AM (Asia/Tokyo)',
        'End',
        'Here: May 1, 2026 10:10 PM (Europe/Madrid)',
        'In the file: May 2, 2026 6:00 AM (Asia/Tokyo)',
        'Dose',
        'Here: 1 × Blue pill (1 pill = 80 mg)',
        'In the file: 120 mg, estimate ± 10',
        'Route',
        'Here: Oral',
        'In the file: Rectal',
        'Stomach',
        'Here: Empty',
        'In the file: Half full',
        'Taken by',
        'Here: Me',
        'In the file: Ana',
        'Time zone',
        'Here: Europe/Madrid',
        'In the file: Asia/Tokyo',
        'Notes',
        'Here: with Ana',
        'In the file: at home (added after yours)',
        'MDMA: it was taken',
      ]);
      expect(
        texts(),
        isNot(matches(RegExp('log(ged)?', caseSensitive: false))),
      );
    });

    appTest('about a similar dose show what differs and what each answer '
        'does', (tester) async {
      useTallScreen(tester);
      final plan = planOf(device: plannedSimilar, file: similarJournal);
      await openAt(tester, ImportFlowPreview(plan));
      List<String> shown(int card) => [
        for (final e
            in find
                .descendant(
                  of: find.byType(ImportQuestionCard).at(card),
                  matching: find.byType(Text),
                )
                .evaluate())
          (e.widget as Text).data!.replaceAll('\u202f', ' '),
      ];
      const similar =
          'The file has a similar dose, as a record of its own. If it is this '
          'one, check the box: this one gets the details of the file, and no '
          'other is added. If you leave it clear, both are kept: this one '
          'stays planned, and the one in the file is added as taken.';
      const taken =
          'Your journal already has a similar dose as taken: 100 µg, May 2, '
          '2026 3:04 AM (Europe/Madrid). If it is the one in the file, it '
          'counts twice whatever you answer: after the import, delete the '
          'one your journal already had as taken.';
      expect(shown(0), [
        'LSD',
        'Planned here: 100 µg, May 1, 2026 10:00 PM (Europe/Madrid)',
        similar,
        'Time',
        'Here: May 1, 2026 10:00 PM (Europe/Madrid)',
        'In the file: May 1, 2026 10:20 PM (Europe/Madrid)',
        'Dose',
        'Here: 100 µg',
        'In the file: 110 µg',
        'Route',
        'Here: Oral',
        'In the file: Sublingual',
        'LSD: it is the same dose',
      ]);
      expect(shown(1), [
        'LSD',
        'Planned here: 100 µg, May 2, 2026 3:00 AM (Europe/Madrid)',
        similar,
        'The file has the same details.',
        taken,
        'LSD: it is the same dose',
      ]);
      expect(
        [
          for (final box in tester.widgetList<CheckboxListTile>(boxes))
            box.value,
        ],
        [false, false],
      );
      expect(filled('Import now'), findsNothing);

      // Both are kept, so none is said to stay planned with its dose uncounted.
      flow.show(ImportFlowPreview(plan, answered: true));
      await tester.pumpAndSettle();
      expect(find.textContaining('that stay planned here'), findsNothing);
      expect(find.text('New: 2'), findsOneWidget);
      expect(filled('Import now'), findsOneWidget);
    });

    appTest('leave out the notice of the doses with the same id only', (
      tester,
    ) async {
      useTallScreen(tester);
      Json journal(List<Json> doses) => {
        'experiences': [
          {'id': 'e1', 'ingestions': doses},
        ],
      };
      // One asked about by its id, one by a similar dose, and one of another
      // substance, which is not asked about and has the notice.
      await openAt(
        tester,
        ImportFlowPreview(
          planOf(
            device: journal([
              {'id': 'i1', 'planned': true},
              {'id': 'i2', 'at': 300, 'planned': true},
              {'id': 'i3', 'at': 600, 'planned': true},
            ]),
            file: journal([
              {'id': 'i1'},
              {'id': 'i4', 'at': 301},
              {'id': 'i3', 'at': 600, 'substance': 'Ketamine'},
            ]),
          ),
        ),
      );
      expect(boxes, findsNWidgets(2));
      expect(find.textContaining('stay planned here: 1.'), findsOneWidget);
    });

    appTest('say what stays when only the device has it', (tester) async {
      useTallScreen(tester);
      Json journal(Json dose) => {
        'experiences': [
          {
            'id': 'e1',
            'ingestions': [
              {'id': 'i1', ...dose},
            ],
          },
        ],
      };
      await openAt(
        tester,
        ImportFlowPreview(
          planOf(
            device: journal({'planned': true, 'end': 10, 'stomach': 'full'}),
            file: journal({}),
          ),
        ),
      );
      // The end, for the same start, and the stomach.
      expect(
        find.text('In the file: not given, so yours stays'),
        findsNWidgets(2),
      );

      // The end here is not that of another start, so it does not stay.
      flow.show(
        ImportFlowPreview(
          planOf(
            device: journal({'planned': true, 'end': 10}),
            file: journal({'at': 5}),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('In the file: not given'), findsOneWidget);
      expect(find.textContaining('so yours stays'), findsNothing);
    });

    appTest('show what else confirming the dose writes into its notes', (
      tester,
    ) async {
      useTallScreen(tester);
      ImportFlowPreview preview(String notes) {
        final [question] = planOf(
          device: plannedNotes(notes),
          file: takenNotes,
        ).plannedHereTakenInFile;
        return ImportFlowPreview(
          ImportPlan(
            mode: ImportMode.merge,
            counts: const {},
            plannedHereTakenInFile: [
              PlannedHereTaken(
                here: question.here,
                inFile: question.inFile,
                noteAdditions: const [PwjOriginalDose(0, 'mg')],
              ),
            ],
          ),
        );
      }

      await openAt(tester, preview(''));
      expect(
        find.text('Also added to your notes: Dose in the imported file: 0 mg'),
        findsOneWidget,
      );
      expect(find.textContaining('has the same details'), findsNothing);

      // An earlier import wrote it already.
      flow.show(preview('home\nDose in the imported file: 0 mg'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Also added'), findsNothing);
    });

    for (final (issue, own) in [
      (PwjIssueKind.zoneAssumed, false),
      (PwjIssueKind.zoneUnknown, false),
      (PwjIssueKind.zeroDose, true),
    ]) {
      appTest('show ${own ? 'the' : 'no'} zone of a file with $issue', (
        tester,
      ) async {
        useTallScreen(tester);
        final questions = planOf(
          device: allDiffersHere,
          file: allDiffersFile,
        ).plannedHereTakenInFile;
        await openAt(
          tester,
          ImportFlowPreview(
            ImportPlan(
              mode: ImportMode.merge,
              counts: const {},
              plannedHereTakenInFile: questions,
              fileIssues: {issue: 1},
            ),
          ),
        );
        final shown = own ? findsWidgets : findsNothing;
        expect(find.text('Time zone'), shown);
        expect(find.textContaining('Asia/Tokyo'), shown);
      });
    }
  });

  group('a replace', () {
    final plan = planOf(
      device: deviceJournal,
      file: fileJournal,
      mode: ImportMode.replace,
    );
    final word = find.byType(TextField);
    final replace = filled('Replace my journal now');
    bool enabled(WidgetTester tester) =>
        tester.widget<FilledButton>(replace).enabled;

    appTest('is never confirmed without the typed word, also when the journal '
        'changed', (tester) async {
      useTallScreen(tester);
      final first = ImportFlowPreview(plan);
      await openAt(tester, first);
      expect(find.text('Deleted from this device: 2'), findsOneWidget);
      expect(find.textContaining('Every experience, ingestion'), findsOne);
      expect(find.textContaining('replaced too'), findsOneWidget);
      expect(
        find.textContaining('GitHub for new substance data by itself stays as'),
        findsOneWidget,
      );
      expect(
        find.textContaining('they stay hidden unless the file is set to show'),
        findsOneWidget,
      );
      expect(filled('Import now'), findsNothing);
      expect(enabled(tester), isFalse);
      await tester.tap(replace, warnIfMissed: false);
      for (final typed in ['REPLAC', 'REPLACE ', 'DELETE']) {
        await tester.enterText(word, typed);
        await tester.pump();
        expect(enabled(tester), isFalse, reason: typed);
        await tester.testTextInput.receiveAction(TextInputAction.done);
      }
      expect(flow.confirmed, isEmpty);

      await tester.enterText(word, 'replace');
      await tester.pump();
      await tap(tester, replace);
      expect(flow.confirmed, [same(first)]);

      // The journal changed: what was typed was for the other numbers.
      final second = ImportFlowPreview(plan, journalChanged: true);
      flow.show(second);
      await tester.pumpAndSettle();
      expect(find.textContaining('the numbers here are new'), findsOneWidget);
      expect(tester.widget<TextField>(word).controller!.text, isEmpty);
      expect(enabled(tester), isFalse);
      await tester.tap(replace, warnIfMissed: false);
      expect(flow.confirmed, hasLength(1));

      await tester.enterText(word, 'REPLACE');
      await tester.pump();
      await tap(tester, replace);
      expect(flow.confirmed, [same(first), same(second)]);
    });

    appTest('says which reminders do not stay', (tester) async {
      useTallScreen(tester);
      final file = mergeIncoming(const {
        'format': 'pwjJson',
        'file': <String, Object?>{},
      });
      final device = mergeDocument(const {
        'customSubstances': [
          {'id': 's1', 'name': 'Tea', 'units': 'g'},
        ],
        'reminders': [
          {'id': 'm1', 'substance': 's1'},
          {'id': 'm2'},
        ],
      });
      await openAt(
        tester,
        ImportFlowPreview(planImport(device, file, ImportMode.replace)),
      );
      expect(
        find.textContaining('other reminders and your settings'),
        findsOne,
      );
      expect(find.textContaining('Your reminders and settings'), findsNothing);
      expect(find.textContaining('1 frequency alert is deleted'), findsOne);
    });

    appTest('offers an export first, and waits for it', (tester) async {
      useTallScreen(tester);
      await openAt(tester, ImportFlowPreview(plan));
      await tap(tester, outlined('Export first'));
      expect(find.byType(ExportScreen), findsOneWidget);
      expect(flow.cancels, 0);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(ExportScreen), findsNothing);
      expect(replace, findsOneWidget);
      expect(flow.cancels, 0);
    });

    appTest('says which records are lost for good, and that no export can '
        'save them', (tester) async {
      useTallScreen(tester);
      await openAt(tester, ImportFlowPreview(unreadablePlan()));
      expect(find.textContaining('lost for good: 2.'), findsOneWidget);
      expect(find.text('Deleted ones that cannot be read: 2'), findsOneWidget);
      expect(outlined('Export first'), findsNothing);
    });

    appTest('by a file without settings keeps them', (tester) async {
      useTallScreen(tester);
      await openAt(
        tester,
        ImportFlowPreview(pwjPlan(mode: ImportMode.replace)),
      );
      expect(find.textContaining('settings stay'), findsOneWidget);
    });

    appTest('is offered when nothing can be added to a damaged journal', (
      tester,
    ) async {
      await openAt(
        tester,
        const ImportFlowMergeRefused({
          ImportRecordKind.ingestion: 2,
          ImportRecordKind.timedNote: 1,
        }),
      );
      expect(find.text('Your journal has damaged records'), findsOneWidget);
      expect(find.text('2 ingestions'), findsOneWidget);
      expect(find.text('1 timed note'), findsOneWidget);
      expect(find.textContaining('The file is fine'), findsOneWidget);
      await tap(tester, filled('See what replacing would do'));
      expect(flow.calls, ['choose replace']);
      await tap(tester, cancel);
      expect(flow.cancels, 1);
    });
  });

  group('leaving', () {
    final preview = ImportFlowPreview(planOf(file: fileJournal));
    for (final (screen, state) in <(Type, ImportFlowState)>[
      (ImportScreen, const ImportFlowPicking()),
      (ImportScreen, const ImportFlowReading()),
      (ImportScreen, preview),
      (ImportScreen, ImportFlowDone(ImportSummary.of(preview.plan))),
      (ImportPasswordScreen, const ImportFlowPassword(attemptsLeft: 3)),
      (ImportPasswordScreen, const ImportFlowDecrypting()),
    ]) {
      for (final (way, leave)
          in <(String, Future<void> Function(WidgetTester))>[
            ('Back', (tester) => tester.binding.handlePopRoute()),
            (
              'a pop by the navigator',
              (tester) async =>
                  Navigator.of(tester.element(find.byType(screen))).pop(),
            ),
          ]) {
        appTest('$screen at ${state.runtimeType} by $way cancels at once', (
          tester,
        ) async {
          await open(tester);
          if (screen == ImportPasswordScreen) {
            flow.show(const ImportFlowPassword(attemptsLeft: 3));
            await tester.pumpAndSettle();
          }
          flow.show(state);
          await passTransition(tester);
          expect(flow.cancels, 0);

          await leave(tester);
          await tester.pump();
          expect(find.byType(screen), findsOneWidget, reason: 'still leaving');
          expect(flow.cancels, 1);
          await tester.pumpAndSettle();
          expect(find.byType(screen), findsNothing);
          expect(flow.cancels, 1, reason: 'once');
          expect(find.byType(ScaffoldMessenger), findsOneWidget);
          expect(find.byType(SnackBar), findsNothing);
        });
      }
    }

    for (final (after, says) in [
      (const ImportFlowIdle(), 'Import cancelled.'),
      (ImportFlowDone(ImportSummary.of(preview.plan)), 'finished before'),
    ]) {
      appTest('a write says "$says"', (tester) async {
        await openAt(tester, const ImportFlowWriting(ImportMode.replace));
        flow.afterCancel = after;
        await tester.binding.handlePopRoute();
        await passTransition(tester);
        expect(find.byType(ImportScreen), findsNothing);
        expect(find.textContaining(says), findsOneWidget);
      });
    }

    appTest('a write that is being cancelled says how it ended once', (
      tester,
    ) async {
      await openAt(tester, const ImportFlowWriting(ImportMode.merge));
      flow.cancelling = Completer();
      await tester.tap(cancel);
      await tester.pump();
      await tester.binding.handlePopRoute();
      await passTransition(tester);
      expect(find.byType(ImportScreen), findsNothing);
      expect(find.byType(SnackBar), findsNothing, reason: 'not known yet');
      flow.cancelling!.complete();
      await passTransition(tester);
      expect(find.textContaining('Import cancelled.'), findsOneWidget);
      // A second message would wait for the first one to go.
      await tester.pump(const Duration(seconds: 10));
      await passTransition(tester);
      expect(find.byType(SnackBar), findsNothing);
    });

    appTest('shows the same while it slides away', (tester) async {
      await openAt(tester, const ImportFlowWriting(ImportMode.replace));
      await tester.binding.handlePopRoute();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(flow.cancels, 1);
      expect(find.textContaining('Replacing your journal'), findsOneWidget);
      expect(filled('Choose a file'), findsNothing);
      await passTransition(tester);
      expect(find.byType(ImportScreen), findsNothing);
    });

    appTest('by the router cancels too', (tester) async {
      await openAt(tester, const ImportFlowReading());
      GoRouter.of(tester.element(find.byType(ImportScreen))).go('/journal');
      await passTransition(tester);
      expect(flow.cancels, 0, reason: 'its tab keeps it');
      GoRouter.of(tester.element(find.byType(NavigationBar))).go('/settings');
      await passTransition(tester);
      expect(find.byType(ImportScreen), findsNothing);
      expect(flow.cancels, 1);
    });

    for (final (screen, state) in <(Type, ImportFlowState)>[
      (ImportScreen, const ImportFlowReading()),
      (ImportPasswordScreen, const ImportFlowPassword(attemptsLeft: 3)),
    ]) {
      testWidgets('$screen: the end of the whole tree cancels', (tester) async {
        await openAt(tester, state);
        expect(find.byType(screen), findsOneWidget);
        await unmountApp(tester);
        expect(flow.cancels, greaterThan(0));
      });
    }
  });

  group('the words written into notes', () {
    for (final locale in AppLocalizations.supportedLocales) {
      test('are each one line (${locale.languageCode})', () {
        final l10n = lookupAppLocalizations(locale);
        final wording = importWording(l10n);
        final lines = [
          for (final addition in <PwjNoteAddition>[
            const PwjCoordinates(latitude: 40.5, longitude: -3.25),
            const PwjCoordinates(latitude: 40.5),
            const PwjCoordinates(longitude: -3.25),
            const PwjOverallRating(ShulginOption.twoPlus),
            const PwjOriginalDose(0, 'mg'),
            const PwjOriginalDose(-1.5, ''),
            const PwjOriginalDeviation(2.5, 'mg'),
          ])
            wording.addition(addition),
          wording.titleLabel,
        ];
        expect(lines, isNot(contains(contains('\n'))));
        expect(lines.toSet(), hasLength(lines.length));
        final es = locale.languageCode == 'es';
        expect(lines.take(3), [
          if (es) ...[
            'Coordenadas: latitud 40,5; longitud -3,25',
            'Coordenadas: latitud 40,5',
            'Coordenadas: longitud -3,25',
          ] else ...[
            'Coordinates: latitude 40.5, longitude -3.25',
            'Coordinates: latitude 40.5',
            'Coordinates: longitude -3.25',
          ],
        ]);
        expect(lines[4], endsWith(': 0 mg'));
        expect(lines[5], endsWith(es ? ': -1,5' : ': -1.5'));
        expect(lines[6], endsWith(es ? ': 2,5 mg' : ': 2.5 mg'));
        expect(wording.titleLabel, isNot(endsWith(':')));
      });
    }
  });

  group('meets the guidelines', () {
    final states = <String, ImportFlowState>{
      'start': const ImportFlowIdle(),
      'password': const ImportFlowPassword(
        attemptsLeft: 1,
        problem: ImportPasswordProblem.notOpened,
      ),
      'questions': ImportFlowPreview(
        planOf(device: plannedJournal, file: takenJournal),
        journalChanged: true,
      ),
      'similar questions': ImportFlowPreview(
        planOf(device: plannedSimilar, file: similarJournal),
      ),
      'replace': ImportFlowPreview(
        planOf(
          device: deviceJournal,
          file: fileJournal,
          mode: ImportMode.replace,
        ),
      ),
      'issues': ImportFlowPreview(pwjPlan(zoneIsFallback: true)),
      'damaged': const ImportFlowMergeRefused({ImportRecordKind.ingestion: 2}),
      'failed': const ImportFlowFailed(ImportFlowProblem.writing),
      'done': ImportFlowDone(ImportSummary.of(planOf(file: fileJournal))),
    };
    for (final MapEntry(key: name, value: state) in states.entries) {
      for (final locale in AppLocalizations.supportedLocales) {
        for (final scale in [1.0, 2.0]) {
          appTest('$name (${locale.languageCode}, ${scale * 100} %)', (
            tester,
          ) async {
            tester.view
              ..physicalSize = const Size(320, 568)
              ..devicePixelRatio = 1;
            addTearDown(tester.view.reset);
            final handle = tester.ensureSemantics();
            try {
              await open(tester, locale: locale, textScale: scale);
              flow.show(state);
              await tester.pumpAndSettle();
              expect(tester.takeException(), isNull);
              // Everything on screen: a button cut short by the edge of the
              // scroll view would count as too small.
              tester.view.physicalSize = const Size(320, 9000);
              await tester.pumpAndSettle();
              for (final guideline in [
                androidTapTargetGuideline,
                iOSTapTargetGuideline,
                labeledTapTargetGuideline,
                textContrastGuideline,
              ]) {
                await expectLater(tester, meetsGuideline(guideline));
              }
            } finally {
              handle.dispose();
            }
          });
        }
      }
    }
  });
}
