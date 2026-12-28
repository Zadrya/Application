// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:zadrya/app.dart';
import 'package:zadrya/core/app_version.dart';
import 'package:zadrya/core/platform/app_icon.dart';
import 'package:zadrya/core/platform/backup_exclusion.dart';
import 'package:zadrya/core/platform/local_notifications.dart';
import 'package:zadrya/core/platform/lost_pick_data.dart';
import 'package:zadrya/core/security/database_key_manager.dart';
import 'package:zadrya/core/security/secure_storage_key_store.dart';
import 'package:zadrya/core/time/time_zones.dart';
import 'package:zadrya/features/backup/application/export_service.dart';
import 'package:zadrya/features/backup/application/import_flow.dart';
import 'package:zadrya/features/backup/data/export_schema_asset.dart';
import 'package:zadrya/features/backup/data/share_sheet.dart';
import 'package:zadrya/features/backup/data/zadrya_container.dart';
import 'package:zadrya/features/backup/domain/export_document_codec.dart';
import 'package:zadrya/features/backup/presentation/export_password_screen.dart';
import 'package:zadrya/features/backup/presentation/export_screen.dart';
import 'package:zadrya/features/backup/presentation/import_password_screen.dart';
import 'package:zadrya/features/backup/presentation/import_screen.dart';
import 'package:zadrya/features/backup/presentation/onboarding_import_on_tabs.dart';
import 'package:zadrya/features/dataset/application/dataset_update.dart';
import 'package:zadrya/features/dataset/data/dataset_assets.dart';
import 'package:zadrya/features/dataset/data/dataset_download_client.dart';
import 'package:zadrya/features/dataset/data/dataset_file_store.dart';
import 'package:zadrya/features/dataset/data/dataset_repository.dart';
import 'package:zadrya/features/dataset/domain/release_verifier.dart';
import 'package:zadrya/features/dataset/domain/semantic_version.dart';
import 'package:zadrya/features/journal/application/journal_providers.dart';
import 'package:zadrya/features/journal/domain/models/ingestion_route.dart';
import 'package:zadrya/features/journal/presentation/calendar_grid.dart';
import 'package:zadrya/features/journal/presentation/calendar_screen.dart';
import 'package:zadrya/features/journal/presentation/experience_body.dart';
import 'package:zadrya/features/journal/presentation/experience_screen.dart';
import 'package:zadrya/features/journal/presentation/journal_screen.dart';
import 'package:zadrya/features/journal/presentation/log_ingestion_screen.dart';
import 'package:zadrya/features/journal/presentation/log_labels.dart';
import 'package:zadrya/features/journal/presentation/substance_picker.dart';
import 'package:zadrya/features/journal/presentation/timeline/experience_timeline.dart';
import 'package:zadrya/features/onboarding/application/launch_controller.dart';
import 'package:zadrya/features/onboarding/data/platform_initialization_ports.dart';
import 'package:zadrya/features/onboarding/presentation/choice_screen.dart';
import 'package:zadrya/features/onboarding/presentation/welcome_screen.dart';
import 'package:zadrya/features/onboarding/presentation/wipe_screen.dart';
import 'package:zadrya/features/reminders/presentation/reminders_screen.dart';
import 'package:zadrya/features/settings/presentation/settings_screen.dart';
import 'package:zadrya/features/stats/presentation/stats_screen.dart';
import 'package:zadrya/features/surfaces/data/android_live_display.dart';
import 'package:zadrya/features/surfaces/data/live_display_port.dart';
import 'package:zadrya/features/surfaces/data/surface_store.dart';
import 'package:zadrya/features/surfaces/domain/surface_content.dart';
import 'package:zadrya/features/surfaces/domain/surface_content_codec.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

import '../test/features/backup/fake_import_file_picker.dart';
import '../test/features/backup/merge_cases.dart';
import '../test/features/dataset/data/fake_github.dart';
import '../test/features/dataset/domain/release_builder.dart';
import '../test/features/dataset/domain/signing_helpers.dart';

/// Pumps until [finder] finds something: the initialization runs real I/O
/// (the key store, the database, the dataset), so a fixed number of frames
/// is not enough.
Future<void> pumpUntilFound(
  WidgetTester tester,
  Finder finder, {
  Duration timeout = const Duration(seconds: 60),
}) async {
  final end = DateTime.now().add(timeout);
  while (finder.evaluate().isEmpty) {
    if (DateTime.now().isAfter(end)) {
      throw TestFailure('timed out waiting for $finder');
    }
    await tester.pump(const Duration(milliseconds: 100));
  }
  await tester.pumpAndSettle();
}

/// Starts the app as a new process would: a new ProviderScope, so nothing is
/// kept from an earlier launch in this test.
/// Starts the app as `main()` does: the time zone database first (ADR 0021),
/// which the calendar, the stats and the zone labels need.
///
/// [overrides] replace only what a test cannot operate, such as the system
/// share sheet.
Future<void> launchApp(
  WidgetTester tester, {
  List<Override> overrides = const [],
}) async {
  initializeTimeZoneDatabase();
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: overrides,
      child: const ZadryaApp(),
    ),
  );
}

/// Stands in for the system share sheet, which a test cannot operate: keeps
/// each file and its bytes, read while the staging file exists.
final class RecordingShareSheet implements ShareSheet {
  final List<({File file, Uint8List bytes})> shared = [];

  @override
  Future<ShareOutcome> share(File file, {required String mimeType}) async {
    shared.add((file: file, bytes: await file.readAsBytes()));
    return ShareOutcome.shared;
  }
}

Future<void> tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pump();
}

/// Pumps until [condition] holds, without settling: a snackbar lasts 5 s of
/// real time, and pumpAndSettle can outlast it.
Future<void> pollUntil(
  WidgetTester tester,
  bool Function() condition, {
  required String description,
  Duration timeout = const Duration(seconds: 60),
}) async {
  final end = DateTime.now().add(timeout);
  while (!condition()) {
    if (DateTime.now().isAfter(end)) {
      printTexts(find.byType(MaterialApp));
      throw TestFailure('timed out waiting for $description');
    }
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Pumps until [finder] finds something, without settling.
Future<void> pollUntilFound(WidgetTester tester, Finder finder) => pollUntil(
  tester,
  () => finder.evaluate().isNotEmpty,
  description: '$finder',
);

/// Pumps until no snackbar says [message] any more (its 5 s and its exit
/// animation), so that it cannot take the next tap.
Future<void> pollUntilSnackBarGone(WidgetTester tester, String message) =>
    pollUntil(
      tester,
      () => find
          .descendant(of: find.byType(SnackBar), matching: find.text(message))
          .evaluate()
          .isEmpty,
      description: 'the snackbar "$message" to close',
    );

/// Scrolls the vertical list of [screen] (down, or up with a negative
/// [delta]) until [finder] is built, then brings its first match into view
/// (pass the finder itself: `.first` of a finder with no match throws). A
/// lazy list builds only what is near the screen. It moves the scroll position
/// directly rather than dragging, because a drag starts at the list's
/// center, which on a phone can be a chart with its own gestures.
Future<void> scrollToIn(
  WidgetTester tester,
  Finder finder, {
  required Finder screen,
  double delta = 200,
}) async {
  final list = find
      .descendant(of: screen, matching: find.byType(Scrollable))
      .evaluate()
      .map((e) => (e as StatefulElement).state as ScrollableState)
      .firstWhere((s) => s.position.axis == Axis.vertical);
  final position = list.position;
  // Start from the end the search moves away from, so an item above (or
  // below) the current position is not skipped.
  if (finder.evaluate().isEmpty) {
    position.jumpTo(
      delta > 0 ? position.minScrollExtent : position.maxScrollExtent,
    );
    await tester.pump();
  }
  while (finder.evaluate().isEmpty) {
    final atEnd = delta > 0
        ? position.pixels >= position.maxScrollExtent
        : position.pixels <= position.minScrollExtent;
    if (atEnd) {
      throw TestFailure('Scrolled to the end without finding $finder');
    }
    position.jumpTo(
      (position.pixels + delta).clamp(
        position.minScrollExtent,
        position.maxScrollExtent,
      ),
    );
    await tester.pump();
  }
  await tester.ensureVisible(finder.first);
  await tester.pumpAndSettle();
}

/// Prints every text under [screen], to show on a device what a failed
/// check saw instead.
void printTexts(Finder screen) {
  final texts = find
      .descendant(of: screen, matching: find.byType(Text))
      .evaluate()
      .map(
        (e) =>
            (e.widget as Text).data ??
            (e.widget as Text).textSpan?.toPlainText(),
      )
      .toList();
  debugPrint('Texts on screen: $texts');
}

/// From the journal list, logs [dose] in the default unit of the catalog
/// substance [substance] by the route the form chooses, or else by mouth, and
/// taps Save without
/// settling, so that the caller can still reach the undo snackbar.
Future<void> logCatalogDose(
  WidgetTester tester,
  AppLocalizations l10n, {
  required String substance,
  required String dose,
}) async {
  await tapVisible(tester, find.byTooltip(l10n.logIngestionTitle));
  await pumpUntilFound(tester, find.byType(LogIngestionScreen));
  await tapVisible(tester, find.text(l10n.logSubstanceChoose));
  await pumpUntilFound(tester, find.byType(SubstancePickerScreen));
  await tester.enterText(find.byType(TextField), substance);
  await tester.pumpAndSettle();
  await tapVisible(tester, find.widgetWithText(ListTile, substance).last);
  await tester.pumpAndSettle();
  // A substance with several routes that was never logged starts without one.
  final route = find.byType(DropdownButtonFormField<IngestionRoute>);
  if (tester.state<FormFieldState<IngestionRoute>>(route).value == null) {
    await tapVisible(tester, route);
    await tester.pumpAndSettle();
    await tester.tap(find.text(l10n.logRouteOral).last);
    await tester.pumpAndSettle();
  }
  await tester.enterText(
    find.widgetWithText(TextField, l10n.logDoseLabel),
    dose,
  );
  await tester.pumpAndSettle();
  // Close the keyboard first, so it cannot cover the snackbar later.
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pumpAndSettle();
  // The form is a lazy list: on a phone the Save button is built only once
  // it is scrolled into view.
  final save = find.widgetWithText(FilledButton, l10n.logSave);
  await scrollToIn(tester, save, screen: find.byType(LogIngestionScreen));
  await tester.tap(save);
  await tester.pump();
}

/// Whether tool/android-integration-test.sh grants the permission to notify,
/// beside the tests.
const bool areNotificationsGranted = bool.fromEnvironment(
  'ZADRYA_NOTIFICATIONS_GRANTED',
);

/// What the system says of the live display. A limit of its own, so that one
/// that never answers fails the test and does not hang the job.
Future<LiveDisplayState> lookAtLiveDisplay() =>
    LiveDisplayPort.forPlatform().look().timeout(const Duration(seconds: 20));

/// Waits, for [timeout] at most, until the system says one of [states], and
/// gives what it said last. The log of the CI job shows it, on iOS because
/// `tool/ios-integration-test.sh` lets that line through.
Future<LiveDisplayState> liveDisplayWithin(
  WidgetTester tester,
  Set<LiveDisplayState> states, {
  Duration timeout = const Duration(seconds: 20),
}) async {
  final end = DateTime.now().add(timeout);
  var said = await lookAtLiveDisplay();
  while (!states.contains(said) && DateTime.now().isBefore(end)) {
    await tester.pump(const Duration(milliseconds: 500));
    said = await lookAtLiveDisplay();
  }
  debugPrint('The live display: ${said.name}');
  return said;
}

/// Whether the test may answer the question with a yes. On Android the system
/// asks after one that finds no permission, in a dialog that no test can
/// answer: so only once the permission is there.
Future<bool> mayAskForLiveDisplay() async =>
    !Platform.isAndroid ||
    await waitUntilAllowed(
      () async => await lookAtLiveDisplay() == LiveDisplayState.nothing,
    );

/// Checks that one is on show after a yes. On iOS a simulator may refuse to
/// start one, which the Swift tests allow too, but never `unknown`: that is
/// also what a missing channel reads as.
Future<void> expectLiveDisplay(WidgetTester tester) async => expect(
  await liveDisplayWithin(tester, {LiveDisplayState.onShow}),
  isIn({
    LiveDisplayState.onShow,
    if (Platform.isIOS) ...{
      LiveDisplayState.nothing,
      LiveDisplayState.notAllowed,
    },
  }),
);

/// Checks that none is on show.
Future<void> expectNoLiveDisplay() async => expect(
  await lookAtLiveDisplay(),
  isIn({LiveDisplayState.nothing, LiveDisplayState.notAllowed}),
);

/// Whether the app may post notifications on Android. In CI
/// tool/android-integration-test.sh grants that once the app is installed,
/// beside the tests, and says so here: then this waits for it.
Future<bool> waitUntilAllowed(Future<bool> Function() isAllowed) async {
  final waited = Stopwatch()..start();
  while (!await isAllowed()) {
    if (!areNotificationsGranted) return false;
    expect(
      waited.elapsed,
      lessThan(const Duration(seconds: 60)),
      reason:
          'the app never got POST_NOTIFICATIONS: see '
          'tool/android-integration-test.sh',
    );
    await Future<void>.delayed(const Duration(milliseconds: 250));
  }
  return true;
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  // UC-01 on the device: the real Keychain or Keystore, the real backup
  // exclusion, SQLite3MultipleCiphers and the bundled dataset.
  group('first launch', () {
    final keyStore = SecureStorageKeyStore();
    late AppDirectories directories;

    setUpAll(() async {
      directories = await appDirectories();
      // Start from a fresh install: the database first, then its key (never
      // a database without its key, even here).
      for (final directory in [directories.database, directories.dataset]) {
        if (directory.existsSync()) await directory.delete(recursive: true);
      }
      await keyStore.delete();
    });

    testWidgets('welcome, then the choice, then the tabs', (tester) async {
      await launchApp(tester);
      await pumpUntilFound(tester, find.byType(WelcomeScreen));
      final l10n = AppLocalizations.of(
        tester.element(find.byType(WelcomeScreen)),
      );
      expect(await keyStore.read(), isNull, reason: 'no key before welcome');

      await tapVisible(tester, find.text(l10n.ageConfirmation));
      await tester.pumpAndSettle();
      await tapVisible(tester, find.text(l10n.welcomeContinue));
      await pumpUntilFound(tester, find.byType(ChoiceScreen));

      expect(await keyStore.read(), isNotNull);
      final header = directories.databaseFile.readAsBytesSync().take(15);
      expect(header, isNot(ascii.encode('SQLite format 3')));

      await tapVisible(tester, find.text(l10n.startFresh));
      await pumpUntilFound(tester, find.byType(JournalScreen));
    });

    testWidgets('a later launch checks and opens the tabs directly', (
      tester,
    ) async {
      final key = await keyStore.read();
      expect(key, isNotNull, reason: 'left by the first launch');

      await launchApp(tester);
      await pumpUntilFound(tester, find.byType(JournalScreen));

      expect(find.byType(WelcomeScreen), findsNothing);
      expect(await keyStore.read(), key, reason: 'the key is never replaced');
    });

    // UC-02 on the device: the bundled dataset, the encrypted database and
    // the real time zone channel.
    testWidgets('logs an ingestion from the Journal tab', (tester) async {
      await launchApp(tester);
      await pumpUntilFound(tester, find.byType(JournalScreen));
      final l10n = AppLocalizations.of(
        tester.element(find.byType(JournalScreen)),
      );

      await logCatalogDose(tester, l10n, substance: 'Caffeine', dose: '100');

      // Undo deletes it through the real database and says so. The snackbar
      // lasts 5 s of real time, so its action is tapped as soon as it can be
      // hit (it slides in, and the closed route may still be leaving),
      // without settling first (pumpAndSettle can outlast the snackbar).
      final undo = find
          .widgetWithText(SnackBarAction, l10n.logUndo)
          .hitTestable();
      await pollUntilFound(tester, undo);
      expect(find.text(l10n.logSaved), findsOneWidget);
      await tester.tap(undo);
      await tester.pump();
      await pumpUntilFound(tester, find.text(l10n.logUndone));
      expect(find.byType(LogIngestionScreen), findsNothing);
    });

    // UC-02, UC-03, UC-04 and UC-07 end to end, and the Stats tab: one
    // experience from the log to its deletion, through the real database.
    testWidgets('the journal flow, from logging to deleting', (tester) async {
      // A catalog name from the bundled dataset, not a string of the app.
      const substance = 'Caffeine';
      // What the user types: not a string of the app either.
      const title = 'End to end check';
      await launchApp(tester);
      await pumpUntilFound(tester, find.byType(JournalScreen));
      final l10n = AppLocalizations.of(
        tester.element(find.byType(JournalScreen)),
      );
      final journal = find.byType(JournalScreen);
      final experienceScreen = find.byType(ExperienceBody);
      final navigation = find.byType(NavigationBar);
      // The unit is the dataset's, stored with the dose: not a string of the
      // app.
      String mg(num amount) =>
          l10n.experienceDose(formatDose(l10n, amount), 'mg');
      // The previous test's Undo removed its experience, so the journal
      // starts empty and every card below is this test's.
      await pollUntilFound(tester, find.text(l10n.journalListEmpty));

      // 1. Log 100 mg; its experience is a card in the list.
      await logCatalogDose(tester, l10n, substance: substance, dose: '100');
      await pollUntilFound(
        tester,
        find.widgetWithText(SnackBarAction, l10n.logUndo).hitTestable(),
      );
      final card = find.descendant(of: journal, matching: find.text(substance));

      // UC-10: nothing is on show before the answer, and a yes brings it. The
      // question comes under the first experience, and on a small screen its
      // answers are reached by scrolling: the card is looked for after it.
      final question = find.text(l10n.liveDisplayQuestionTitle);
      await pollUntilFound(tester, question);
      await expectNoLiveDisplay();
      final isYes = await mayAskForLiveDisplay();
      await tapVisible(
        tester,
        find.text(
          isYes ? l10n.liveDisplayAnswerWithNames : l10n.liveDisplayAnswerNo,
        ),
      );
      await pollUntil(
        tester,
        () => question.evaluate().isEmpty,
        description: 'the question to go',
      );
      if (isYes) {
        await expectLiveDisplay(tester);
      } else {
        await expectNoLiveDisplay();
      }
      await pollUntilFound(tester, card);
      expect(card, findsOneWidget);

      // 2. Search for it, then for something absent, then clear the search.
      final search = find.widgetWithText(TextField, l10n.journalListSearch);
      // Lower case and a prefix: the search folds case.
      await tester.enterText(search, 'caff');
      await pollUntilFound(tester, find.text(l10n.journalListResults(1)));
      expect(card, findsOneWidget);
      await tester.enterText(search, 'zzzz');
      await pollUntilFound(tester, find.text(l10n.journalListNoResults));
      expect(card, findsNothing);
      await tapVisible(tester, find.byTooltip(l10n.journalListClearSearch));
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      expect(card, findsOneWidget);
      expect(find.text(l10n.journalListNoResults), findsNothing);

      // 3. Open it: the timeline and the dose.
      await tapVisible(tester, card);
      await pumpUntilFound(tester, find.byType(ExperienceTimeline));
      // The list builds only what is near the screen, and on a phone the
      // timeline fills it: scroll to the dose before looking for it.
      final dose = find.textContaining(mg(100));
      try {
        await scrollToIn(tester, dose, screen: experienceScreen);
      } catch (_) {
        printTexts(experienceScreen);
        rethrow;
      }
      expect(dose, findsWidgets);
      final total = find.text(l10n.experienceTotalLine(substance, mg(100)));
      await scrollToIn(tester, total, screen: experienceScreen);
      expect(total, findsOneWidget);

      // 4. Edit the title; the edit offers its undo. The log's snackbar has
      // an "Undo" too: wait until it is gone, so the one found below is the
      // edit's.
      await pollUntil(
        tester,
        () => find.byType(SnackBar).evaluate().isEmpty,
        description: 'no snackbar on screen',
      );
      await scrollToIn(
        tester,
        find.text(l10n.experienceEditDetails),
        screen: experienceScreen,
        delta: -200,
      );
      await tapVisible(tester, find.text(l10n.experienceEditDetails));
      await pumpUntilFound(tester, find.byType(AlertDialog));
      await tester.enterText(
        find.widgetWithText(TextField, l10n.experienceTitleLabel),
        title,
      );
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.widgetWithText(FilledButton, l10n.experienceSave),
        ),
      );
      await tester.pump();
      await pollUntilFound(
        tester,
        find.descendant(
          of: find.byType(SnackBar),
          matching: find.text(l10n.experienceSaved),
        ),
      );
      expect(
        find.widgetWithText(SnackBarAction, l10n.experienceUndo),
        findsOneWidget,
      );
      // The title heads the list, above what a phone may still have built.
      await scrollToIn(
        tester,
        find.descendant(of: experienceScreen, matching: find.text(title)),
        screen: experienceScreen,
        delta: -200,
      );

      // 5. Plan a redose of 50 mg at the suggested time: it is planned and
      // not counted in the totals.
      await pollUntilSnackBarGone(tester, l10n.experienceSaved);
      final planAction = find.text(l10n.redosePlanAction);
      await scrollToIn(tester, planAction, screen: experienceScreen);
      await tapVisible(tester, planAction);
      await pumpUntilFound(tester, find.byType(LogIngestionScreen));
      await tester.enterText(
        find.widgetWithText(TextField, l10n.logDoseLabel),
        '50',
      );
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      final save = find.widgetWithText(FilledButton, l10n.logSave);
      await scrollToIn(tester, save, screen: find.byType(LogIngestionScreen));
      // Save waits for the suggested time, computed once the catalog and
      // the journal are read (Caffeine by mouth has the durations it needs).
      await pollUntil(
        tester,
        () => tester.widget<FilledButton>(save).onPressed != null,
        description: 'the redose to be ready to save',
      );
      // The form may have moved while the suggestion was read.
      await tester.ensureVisible(save);
      await tester.pumpAndSettle();
      await tester.tap(save);
      await tester.pump();
      await pollUntilFound(tester, find.text(l10n.redosePlanned));
      // The experience stays built under the closing form: wait until it is
      // on top again.
      await pollUntilFound(tester, experienceScreen.hitTestable());
      final planned = find.text(l10n.experiencePlanned);
      await scrollToIn(tester, planned, screen: experienceScreen);
      expect(planned, findsOneWidget);
      // The totals come after the ingestions: scroll down to them.
      final plannedTotal = find.text(
        l10n.experienceTotalLine(substance, mg(100)),
      );
      await scrollToIn(tester, plannedTotal, screen: experienceScreen);
      expect(plannedTotal, findsOneWidget);

      // 6. Mark it as taken: no longer planned, and counted in the totals.
      final markTaken = find.widgetWithText(
        OutlinedButton,
        l10n.redoseMarkTaken,
      );
      await pollUntilSnackBarGone(tester, l10n.redosePlanned);
      await scrollToIn(tester, markTaken, screen: experienceScreen);
      await tester.tap(markTaken);
      await tester.pump();
      await pollUntilFound(
        tester,
        find.widgetWithText(SnackBarAction, l10n.experienceUndo).hitTestable(),
      );
      final newTotal = find.text(l10n.experienceTotalLine(substance, mg(150)));
      await scrollToIn(tester, newTotal, screen: experienceScreen);
      expect(newTotal, findsOneWidget);
      expect(planned, findsNothing);
      expect(markTaken, findsNothing);

      // 7. The calendar marks today; Back returns to the list.
      await tester.pageBack();
      await pumpUntilFound(
        tester,
        find.descendant(of: journal, matching: find.text(title)),
      );
      await tapVisible(tester, find.byTooltip(l10n.calendarOpen));
      await pumpUntilFound(tester, find.byType(CalendarScreen));
      // Today in the month shown (adjacent months are built too, and may
      // show today among their trailing days). A run that crosses midnight
      // still finds it: the dose marked as taken is at the current time.
      final today = find.byWidgetPredicate(
        (w) =>
            w is CalendarDayCell &&
            w.isToday &&
            w.day.isInMonth &&
            w.day.substances.contains(substance),
      );
      try {
        await pumpUntilFound(tester, today);
      } catch (_) {
        final cells = find
            .byType(CalendarDayCell)
            .evaluate()
            .map((e) => e.widget as CalendarDayCell)
            .where((c) => c.isToday || c.day.substances.isNotEmpty)
            .map(
              (c) =>
                  '${c.day.date} today=${c.isToday} '
                  'inMonth=${c.day.isInMonth} ${c.day.substances}',
            )
            .toList();
        debugPrint('Calendar cells: $cells');
        printTexts(find.byType(CalendarScreen));
        rethrow;
      }
      expect(today, findsOneWidget);
      await tester.pageBack();
      await pumpUntilFound(tester, journal);
      expect(find.byType(CalendarScreen), findsNothing);

      // 8. The Stats tab counts both doses of the substance.
      await tapVisible(
        tester,
        find.descendant(of: navigation, matching: find.text(l10n.statsTab)),
      );
      final stats = find.byType(StatsScreen);
      await pumpUntilFound(
        tester,
        find.descendant(of: stats, matching: find.text(substance)),
      );
      expect(
        find.descendant(of: stats, matching: find.text(l10n.statsDoseCount(2))),
        findsOneWidget,
      );

      // 9. Back to Journal: delete both ingestions; the last one asks first,
      // then deletes the experience and returns to the list.
      await tapVisible(
        tester,
        find.descendant(of: navigation, matching: find.text(l10n.journalTab)),
      );
      final titled = find.descendant(of: journal, matching: find.text(title));
      await pumpUntilFound(tester, titled);
      await tapVisible(tester, titled);
      await pumpUntilFound(tester, experienceScreen);
      final menus = find.byTooltip(l10n.experienceItemActions(substance));
      await scrollToIn(tester, menus, screen: experienceScreen);
      expect(menus, findsNWidgets(2));

      await tapVisible(tester, menus.first);
      await pumpUntilFound(tester, find.text(l10n.experienceDelete));
      await tester.tap(find.text(l10n.experienceDelete));
      await tester.pump();
      await pollUntilFound(tester, find.text(l10n.experienceDeleted));
      await pollUntil(
        tester,
        () => menus.evaluate().length == 1,
        description: 'one ingestion left',
      );
      await pollUntilSnackBarGone(tester, l10n.experienceDeleted);

      await tapVisible(tester, menus);
      await pumpUntilFound(tester, find.text(l10n.experienceDelete));
      await tester.tap(find.text(l10n.experienceDelete));
      await tester.pump();
      await pumpUntilFound(tester, find.text(l10n.experienceDeleteLastTitle));
      await tester.tap(
        find.widgetWithText(FilledButton, l10n.experienceDeleteLastConfirm),
      );
      await tester.pump();
      await pollUntilFound(tester, find.text(l10n.experienceDeletedWhole));
      // The iOS pop transition keeps the experience route in the tree until
      // it finishes, while the list below is already hit-testable.
      await pollUntil(
        tester,
        () => find.byType(ExperienceScreen).evaluate().isEmpty,
        description: 'the experience screen to close',
      );
      await pollUntilFound(tester, journal.hitTestable());
      await pollUntil(
        tester,
        () => titled.evaluate().isEmpty,
        description: 'the card to leave the list',
      );
    });

    // UC-13 on the device: the real files, database and verification, with an
    // injected HTTP client in place of the only one the app can build, and a
    // throwaway signing key. No request leaves the device.
    testWidgets('checks for new substance data, uses it at the next start and '
        'restores the bundled dataset', (tester) async {
      final signer = await TestSigner.generate('integration');
      final bundledBytes = await loadAssetBytes(
        rootBundle,
        bundledDatasetAsset,
      );
      final schemas = await loadVendoredSchemas(rootBundle);
      final bundled = loadBundledDataset(bundledBytes, schemas).dataset;
      final bundledVersion = bundled.datasetVersion;
      final newVersion = SemanticVersion(
        bundledVersion.major,
        bundledVersion.minor,
        bundledVersion.patch + 1,
      );
      final github = FakeGitHub();
      serveLatest(
        github,
        'dataset-v$newVersion',
        await signedRelease(
          signer,
          utf8.encode(
            jsonEncode({
              ...jsonDecode(utf8.decode(bundledBytes)) as Map<String, Object?>,
              'datasetVersion': '$newVersion',
            }),
          ),
        ),
      );
      final overrides = [
        initializationPortsProvider.overrideWith((ref) {
          final ports = PlatformInitializationPorts(
            keys: DatabaseKeyManager(keyStore),
            backup: BackupExclusion.forPlatform(),
            lostPick: LostPickData.forPlatform(),
            notifications: PluginLocalNotifications(),
            surfaces: SurfaceStore.forPlatform(),
            appIcon: const MethodChannelAppIconSwitcher(),
            liveDisplay: LiveDisplayPort.forPlatform(),
            datasetRepository: (database, directory) async => DatasetRepository(
              database: database,
              store: DatasetFileStore(directory),
              bundledBytes: () async => bundledBytes,
              schemas: schemas,
              pinnedKeys: [signer.pinned],
              appVersion: SemanticVersion.parse(appVersion),
            ),
          );
          ref.onDispose(ports.close);
          return ports;
        }),
        datasetDownloadClientFactoryProvider.overrideWithValue(
          () => DatasetDownloadClient(github.client),
        ),
      ];
      final settings = find.byType(SettingsScreen);

      Future<AppLocalizations> openSettings() async {
        await launchApp(tester, overrides: overrides);
        await pumpUntilFound(tester, find.byType(JournalScreen));
        final l10n = AppLocalizations.of(
          tester.element(find.byType(JournalScreen)),
        );
        await tapVisible(
          tester,
          find.descendant(
            of: find.byType(NavigationBar),
            matching: find.text(l10n.settingsTab),
          ),
        );
        await pumpUntilFound(tester, settings);
        return l10n;
      }

      // 1. Automatic checks are off: the start and Settings ask nothing.
      final l10n = await openSettings();
      final checkNow = find.text(l10n.datasetUpdateCheckNowTitle);
      await scrollToIn(tester, checkNow, screen: settings);
      expect(github.requests, isEmpty);

      // 2. "Check now" downloads, verifies and asks; "Later" keeps the
      // dataset in use.
      await tester.tap(checkNow);
      await tester.pump();
      await pollUntilFound(
        tester,
        find.text(l10n.datasetUpdateDialogTitle).hitTestable(),
      );
      expect(github.requests.map((r) => r.url.host).toSet(), {
        'github.com',
        'release-assets.githubusercontent.com',
      });
      final sent = github.requests.length;
      await tapVisible(tester, find.text(l10n.datasetUpdateLater));
      await pumpUntilFound(
        tester,
        find.text(l10n.datasetUpdateReady('$newVersion')),
      );
      final downloaded = find.text(l10n.datasetSettingsSourceDownloaded);
      expect(downloaded, findsNothing);

      // 3. The next start verifies the stored files again and uses them,
      // without a request. A read error is looked for after every frame,
      // because a retry can soon replace it with the details.
      final readFailed = find.text(
        l10n.datasetSettingsReadFailed,
        skipOffstage: false,
      );
      var sawReadError = false;
      var watching = true;
      void watchForReadError(Duration _) {
        if (!watching) return;
        sawReadError = sawReadError || readFailed.evaluate().isNotEmpty;
        tester.binding.addPostFrameCallback(watchForReadError);
      }

      addTearDown(() => watching = false);
      tester.binding.addPostFrameCallback(watchForReadError);
      await openSettings();
      // The section fills in once the database has answered, which can take
      // longer than a scroll to the end of the list: wait for the text.
      await scrollToIn(tester, checkNow, screen: settings);
      await pollUntil(
        tester,
        () => sawReadError || downloaded.evaluate().isNotEmpty,
        description: 'the source of the substance data, or its read error',
      );
      expect(sawReadError, isFalse, reason: 'the section showed a read error');
      await scrollToIn(tester, downloaded, screen: settings);
      expect(find.text('$newVersion'), findsOneWidget);
      expect(github.requests, hasLength(sent));

      // 4. "Restore bundled dataset" goes back.
      await scrollToIn(
        tester,
        find.text(l10n.datasetSettingsRestoreTitle),
        screen: settings,
      );
      await tester.tap(find.text(l10n.datasetSettingsRestoreTitle));
      await pumpUntilFound(tester, find.byType(AlertDialog));
      await tester.tap(find.text(l10n.datasetSettingsRestoreConfirm));
      await tester.pump();
      await pollUntilFound(tester, find.text(l10n.datasetSettingsRestoreDone));
      final bundledSource = find.text(l10n.datasetSettingsSourceBundled);
      await pollUntilFound(tester, bundledSource);
      await scrollToIn(tester, bundledSource, screen: settings);
      expect(downloaded, findsNothing);
      expect(find.text('$bundledVersion'), findsOneWidget);
      expect(github.requests, hasLength(sent));
    });

    // UC-11 on the device: the real database, Argon2id at the export
    // parameters, the real temporary directory and the real screen
    // protection. Only the system share sheet is replaced.
    testWidgets('exports the journal, encrypted and plain', (tester) async {
      const password = 'integration test 11';
      final sheet = RecordingShareSheet();
      await launchApp(
        tester,
        overrides: [shareSheetProvider.overrideWithValue(sheet)],
      );
      await pumpUntilFound(tester, find.byType(JournalScreen));
      final l10n = AppLocalizations.of(
        tester.element(find.byType(JournalScreen)),
      );
      await logCatalogDose(tester, l10n, substance: 'Caffeine', dose: '100');
      await pollUntilFound(
        tester,
        find.descendant(
          of: find.byType(JournalScreen),
          matching: find.text('Caffeine'),
        ),
      );
      await pollUntilSnackBarGone(tester, l10n.logSaved);

      await tapVisible(
        tester,
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text(l10n.settingsTab),
        ),
      );
      await pumpUntilFound(tester, find.byType(SettingsScreen));
      final entry = find.widgetWithText(ListTile, l10n.settingsExport);
      await scrollToIn(tester, entry, screen: find.byType(SettingsScreen));
      await tester.tap(entry);
      await pumpUntilFound(tester, find.byType(ExportScreen));

      // 1. Encrypted.
      await tapVisible(
        tester,
        find.widgetWithText(FilledButton, l10n.exportEncryptedAction),
      );
      final passwordScreen = find.byType(ExportPasswordScreen);
      await pumpUntilFound(tester, passwordScreen);
      for (final label in [
        l10n.exportPasswordLabel,
        l10n.exportPasswordConfirmLabel,
      ]) {
        final field = find.widgetWithText(TextField, label);
        await tester.ensureVisible(field);
        await tester.enterText(field, password);
      }
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      final watch = Stopwatch()..start();
      await tapVisible(
        tester,
        find.descendant(
          of: passwordScreen,
          matching: find.widgetWithText(
            FilledButton,
            l10n.exportEncryptedAction,
          ),
        ),
      );
      await pollUntil(
        tester,
        () => sheet.shared.length == 1,
        description: 'the encrypted file to reach the share sheet',
        timeout: const Duration(minutes: 3),
      );
      debugPrint('Encrypted export: ${watch.elapsedMilliseconds} ms');
      await pollUntil(
        tester,
        () => passwordScreen.evaluate().isEmpty,
        description: 'the password screen to close',
      );
      final encrypted = sheet.shared.single;
      expect(encrypted.file.path, endsWith('.zadrya'));
      expect(encrypted.file.existsSync(), isFalse, reason: 'deleted');
      final document = decodeExportDocument(
        await ZadryaContainer().open(encrypted.bytes, password),
        schema: await loadExportSchema(rootBundle),
      );
      final ingestion = document.experiences.single.ingestions.single;
      expect(ingestion.substanceRef, 'Caffeine');
      expect(ingestion.dose, 100);

      // 2. Plain, after the warning.
      await pollUntilSnackBarGone(tester, l10n.exportShared);
      await tapVisible(
        tester,
        find.widgetWithText(OutlinedButton, l10n.exportPlainAction),
      );
      await pumpUntilFound(tester, find.byType(AlertDialog));
      final confirm = find.widgetWithText(
        TextButton,
        l10n.exportWarningConfirm,
      );
      expect(tester.widget<TextButton>(confirm).onPressed, isNull);
      await tapVisible(tester, find.text(l10n.exportWarningUnderstand));
      await tester.pumpAndSettle();
      await tapVisible(tester, confirm);
      await pollUntil(
        tester,
        () => sheet.shared.length == 2,
        description: 'the plain file to reach the share sheet',
      );
      await pollUntilFound(tester, find.text(l10n.exportShared));
      final plain = sheet.shared.last;
      expect(plain.file.path, endsWith('-unencrypted.json'));
      expect(plain.file.existsSync(), isFalse, reason: 'deleted');
      expect(
        jsonDecode(utf8.decode(plain.bytes)),
        containsPair('formatVersion', 1),
      );
    });

    // UC-12 on the device: an encrypted export comes back into an emptied
    // journal, over the real container, isolates and database. Only the share
    // sheet and the system's picker are replaced; the fake picker copies the
    // file as the plugin does. It leaves the journal as it found it.
    testWidgets('imports an encrypted export, after a wrong password', (
      tester,
    ) async {
      const password = 'integration test 12';
      final sheet = RecordingShareSheet();
      final picker = FakeImportFilePicker(await getTemporaryDirectory());
      await launchApp(
        tester,
        overrides: [
          shareSheetProvider.overrideWithValue(sheet),
          importFilePickerProvider.overrideWithValue(picker),
        ],
      );
      await pumpUntilFound(tester, find.byType(JournalScreen));
      final journal = find.byType(JournalScreen);
      final l10n = AppLocalizations.of(tester.element(journal));
      final container = ProviderScope.containerOf(tester.element(journal));
      // Its own dose: of the tests before, it needs only the onboarding.
      await logCatalogDose(tester, l10n, substance: 'Caffeine', dose: '75');
      await pollUntilFound(tester, find.text('Caffeine'));
      await pollUntilSnackBarGone(tester, l10n.logSaved);

      Future<void> openFromSettings(String title, Type screen) async {
        final entry = find.widgetWithText(ListTile, title);
        await scrollToIn(tester, entry, screen: find.byType(SettingsScreen));
        await tester.tap(entry);
        await pumpUntilFound(tester, find.byType(screen));
      }

      Future<void> back(Type screen) async {
        await tester.binding.handlePopRoute();
        await pollUntil(
          tester,
          () => find.byType(screen).evaluate().isEmpty,
          description: '$screen to close',
        );
      }

      await tapVisible(
        tester,
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text(l10n.settingsTab),
        ),
      );
      await pumpUntilFound(tester, find.byType(SettingsScreen));

      // 1. An encrypted export.
      await openFromSettings(l10n.settingsExport, ExportScreen);
      await tapVisible(
        tester,
        find.widgetWithText(FilledButton, l10n.exportEncryptedAction),
      );
      final exportPassword = find.byType(ExportPasswordScreen);
      await pumpUntilFound(tester, exportPassword);
      for (final label in [
        l10n.exportPasswordLabel,
        l10n.exportPasswordConfirmLabel,
      ]) {
        final field = find.widgetWithText(TextField, label);
        await tester.ensureVisible(field);
        await tester.enterText(field, password);
      }
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await tapVisible(
        tester,
        find.descendant(
          of: exportPassword,
          matching: find.widgetWithText(
            FilledButton,
            l10n.exportEncryptedAction,
          ),
        ),
      );
      await pollUntil(
        tester,
        () => sheet.shared.length == 1,
        description: 'the encrypted file to reach the share sheet',
        timeout: const Duration(minutes: 3),
      );
      await pollUntil(
        tester,
        () => exportPassword.evaluate().isEmpty,
        description: 'the export password screen to close',
      );
      await pollUntilSnackBarGone(tester, l10n.exportShared);
      await back(ExportScreen);
      picker.file = sheet.shared.single.bytes;
      final schema = await loadExportSchema(rootBundle);
      final exported = encodeExportDocument(
        decodeExportDocument(
          await ZadryaContainer().open(sheet.shared.single.bytes, password),
          schema: schema,
        ),
      );
      expect(exported['experiences'], isNotEmpty);

      // 2. The journal is emptied.
      final repository = container.read(experienceRepositoryProvider);
      for (final experience in (await repository.watchAll().first).items) {
        await repository.delete(experience.id);
      }
      expect((await repository.watchAll().first).items, isEmpty);

      // 3. A wrong password, then the right one.
      await openFromSettings(l10n.settingsImport, ImportScreen);
      await tapVisible(
        tester,
        find.widgetWithText(FilledButton, l10n.importPick),
      );
      final importPassword = find.byType(ImportPasswordScreen);
      await pollUntilFound(tester, importPassword);
      await tester.pumpAndSettle();
      expect(picker.copies, isEmpty, reason: 'deleted once it was read');
      Future<void> submit(String typed) async {
        final field = find.widgetWithText(TextField, l10n.exportPasswordLabel);
        await tester.ensureVisible(field);
        await tester.enterText(field, typed);
        FocusManager.instance.primaryFocus?.unfocus();
        await tester.pumpAndSettle();
        await tapVisible(
          tester,
          find.widgetWithText(FilledButton, l10n.importPasswordOpen),
        );
      }

      await submit('$password, but wrong');
      await pollUntil(
        tester,
        () => find.text(l10n.importPasswordNotOpened).evaluate().isNotEmpty,
        description: 'the wrong password to be refused',
        timeout: const Duration(minutes: 3),
      );
      await tester.pumpAndSettle();
      expect((await repository.watchAll().first).items, isEmpty);
      await submit(password);
      await pollUntil(
        tester,
        () => container.read(importFlowProvider) is ImportFlowPreview,
        description: 'the preview',
        timeout: const Duration(minutes: 3),
      );
      await pollUntil(
        tester,
        () => importPassword.evaluate().isEmpty,
        description: 'the import password screen to close',
      );
      await tester.pumpAndSettle();
      expect((await repository.watchAll().first).items, isEmpty);

      // 4. The import, then the same journal again.
      final confirm = find.widgetWithText(
        FilledButton,
        l10n.importConfirmMerge,
      );
      await scrollToIn(tester, confirm, screen: find.byType(ImportScreen));
      await tester.tap(confirm);
      await pollUntilFound(tester, find.text(l10n.importDoneMerge));
      await tester.pumpAndSettle();
      await tapVisible(
        tester,
        find.widgetWithText(FilledButton, l10n.importDoneAction),
      );
      await pollUntil(
        tester,
        () => find.byType(ImportScreen).evaluate().isEmpty,
        description: 'the import to close',
      );
      await openFromSettings(l10n.settingsExport, ExportScreen);
      await tapVisible(
        tester,
        find.widgetWithText(OutlinedButton, l10n.exportPlainAction),
      );
      await pumpUntilFound(tester, find.byType(AlertDialog));
      await tapVisible(tester, find.text(l10n.exportWarningUnderstand));
      await tester.pumpAndSettle();
      await tapVisible(
        tester,
        find.widgetWithText(TextButton, l10n.exportWarningConfirm),
      );
      await pollUntil(
        tester,
        () => sheet.shared.length == 2,
        description: 'the plain file to reach the share sheet',
      );
      final again = jsonDecode(
        utf8.decode(sheet.shared.last.bytes),
      ) as Map<String, Object?>;
      // Everything but the moment of the export.
      expect(
        jsonDecode(jsonEncode({...again, 'exportedAt': null})),
        jsonDecode(jsonEncode({...exported, 'exportedAt': null})),
      );
      await pollUntilSnackBarGone(tester, l10n.exportShared);
      await back(ExportScreen);
      await tapVisible(
        tester,
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text(l10n.journalTab),
        ),
      );
      await pollUntilFound(tester, find.text('Caffeine'));
    });

    // UC-14 on the device: the real key store, database and files. It stops at
    // the choice of the first launch, where the next test goes on.
    testWidgets('wipes everything and starts again', (tester) async {
      await launchApp(tester);
      await pumpUntilFound(tester, find.byType(JournalScreen));
      final l10n = AppLocalizations.of(
        tester.element(find.byType(JournalScreen)),
      );
      final logged = find.descendant(
        of: find.byType(JournalScreen),
        matching: find.text('Caffeine'),
      );
      await logCatalogDose(tester, l10n, substance: 'Caffeine', dose: '100');
      await pollUntilFound(tester, logged);
      await pollUntilSnackBarGone(tester, l10n.logSaved);
      // The answer of the journal flow is still stored, so after a yes there is
      // one again.
      if (!Platform.isAndroid || areNotificationsGranted) {
        await expectLiveDisplay(tester);
      }
      // What Android keeps to know that a name was shown (ADR 0055).
      final support = await getApplicationSupportDirectory();
      final namedNote = File('${support.path}/named-channels/live_display');
      if (Platform.isAndroid && areNotificationsGranted) {
        expect(namedNote.existsSync(), isTrue);
      }
      final oldKey = await keyStore.read();
      final download = File('${directories.dataset.path}/left/over.json')
        ..createSync(recursive: true)
        ..writeAsStringSync('{}');
      // What file_picker keeps when Android ends the app during a pick,
      // planted as its own preferences file (ADR 0043).
      final lostPick = File(
        '${directories.support.parent.path}/shared_prefs/'
        'flutter_file_picker_lost_data.xml',
      );
      if (Platform.isAndroid) {
        lostPick.writeAsStringSync(
          "<?xml version='1.0' encoding='utf-8' standalone='yes' ?>\n"
          '<map><string name="lost_result">{"files":[]}</string></map>',
        );
      }

      // A pending notification, whose text the plugin keeps in preferences of
      // its own on Android (ADR 0055).
      final notifications = PluginLocalNotifications();
      Future<void> plant() => notifications.schedule(
        const LocalNotification(
          id: 7,
          title: 'Reminder',
          body: 'planted text',
          channelName: 'Reminders',
        ),
        DateTime.now().add(const Duration(days: 1)),
      );
      await plant();
      // iOS may refuse one while the user has not allowed notifications.
      if (Platform.isAndroid) {
        expect(await notifications.pendingIds(), {7});

        // The handler finds an alarm by its id alone, as it must when the
        // plugin did not list it: its count is the alarms it cancelled.
        const handler = MethodChannel(PluginLocalNotifications.channelName);
        Future<int?> cancelFrom(int first) =>
            handler.invokeMethod<int>('cancelAlarms', first);
        expect(await cancelFrom(8), 0);
        expect(await cancelFrom(7), 1);
        expect(await cancelFrom(0), 0);
        expect(await notifications.pendingIds(), {7});

        // "clear" does not read the list of the plugin either, and nothing
        // else cancels here, so it finds the alarm by its id too.
        await plant();
        expect(await handler.invokeMethod<bool>('clear'), isTrue);
        expect(await cancelFrom(0), 0);
        expect(await notifications.pendingIds(), isEmpty);
        await plant();
        expect(await notifications.pendingIds(), {7});
      }

      await tapVisible(
        tester,
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text(l10n.settingsTab),
        ),
      );
      await pumpUntilFound(tester, find.byType(SettingsScreen));
      final entry = find.widgetWithText(ListTile, l10n.settingsWipe);
      await scrollToIn(tester, entry, screen: find.byType(SettingsScreen));
      await tester.tap(entry);
      await pumpUntilFound(tester, find.byType(WipeScreen));

      final hold = find.text(l10n.wipeHoldAction);
      await tester.ensureVisible(hold);
      await tester.pumpAndSettle();
      await tester.longPress(hold);
      final word = find.descendant(
        of: find.byType(WipeScreen),
        matching: find.byType(TextField),
      );
      await pumpUntilFound(tester, word);
      await tester.enterText(word, l10n.wipeConfirmationWord);
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await tapVisible(
        tester,
        find.widgetWithText(FilledButton, l10n.wipeAction),
      );

      await pumpUntilFound(tester, find.byType(WelcomeScreen));
      expect(find.text(l10n.wipeCompletedTitle), findsOneWidget);
      await expectNoLiveDisplay();
      expect(namedNote.existsSync(), isFalse);
      expect(await keyStore.read(), isNull);
      expect(directories.databaseFile.existsSync(), isFalse);
      expect(directories.wipeMarker.existsSync(), isFalse);
      expect(download.existsSync(), isFalse);
      expect(lostPick.existsSync(), isFalse);
      expect(await notifications.pendingIds(), isEmpty);
      expect(
        File(
          '${directories.support.parent.path}/shared_prefs/'
          'scheduled_notifications.xml',
        ).existsSync(),
        isFalse,
      );

      await tapVisible(tester, find.text(l10n.ageConfirmation));
      await tester.pumpAndSettle();
      await tapVisible(tester, find.text(l10n.welcomeContinue));
      await pumpUntilFound(tester, find.byType(ChoiceScreen));
      expect(await keyStore.read(), isNot(oldKey));
    });

    // UC-01 with an import, on the device: the real key store, reader, isolates
    // and database. After the wipe, since it needs the fresh
    // install the wipe leaves; it starts from an onboarding closed halfway.
    testWidgets('ends the first launch with an import', (tester) async {
      final picker = FakeImportFilePicker(await getTemporaryDirectory())
        ..file = exportDocumentBytes(
          mergeDocument(const {
            'experiences': [
              {
                'id': 'e1',
                'title': 'Imported at the start',
                'ingestions': [
                  {'id': 'i1'},
                ],
              },
            ],
          }),
        );
      await launchApp(
        tester,
        overrides: [importFilePickerProvider.overrideWithValue(picker)],
      );
      await pumpUntilFound(tester, find.byType(WelcomeScreen));
      final l10n = AppLocalizations.of(
        tester.element(find.byType(WelcomeScreen)),
      );
      await tapVisible(tester, find.text(l10n.ageConfirmation));
      await tester.pumpAndSettle();
      await tapVisible(tester, find.text(l10n.welcomeContinue));
      await pumpUntilFound(tester, find.byType(ChoiceScreen));
      await tapVisible(tester, find.text(l10n.onboardingImportAction));
      await pumpUntilFound(tester, find.byType(ImportScreen));
      await tapVisible(
        tester,
        find.widgetWithText(FilledButton, l10n.importPick),
      );
      await pumpUntilFound(tester, find.text(l10n.importCountsTitle));
      expect(picker.copies, isEmpty, reason: 'deleted once it was read');
      expect(directories.onboardingMarker.existsSync(), isTrue);

      final confirm = find.widgetWithText(
        FilledButton,
        l10n.importConfirmMerge,
      );
      await scrollToIn(tester, confirm, screen: find.byType(ImportScreen));
      await tester.tap(confirm);
      final summary = find.byType(OnboardingImportSummaryScreen);
      await pumpUntilFound(tester, summary);
      expect(directories.onboardingMarker.existsSync(), isFalse);
      await tapVisible(
        tester,
        find.widgetWithText(FilledButton, l10n.importDoneAction),
      );
      // The wipe took the answer with it, so the imported dose brings the
      // question again, and on a small screen its answers scroll the list.
      final question = find.text(l10n.liveDisplayQuestionTitle);
      await pollUntilFound(tester, question);
      await tapVisible(tester, find.text(l10n.liveDisplayAnswerNo));
      await pollUntil(
        tester,
        () => question.evaluate().isEmpty,
        description: 'the question to go',
      );
      await pollUntilFound(tester, find.text('Imported at the start'));
      expect(summary, findsNothing);
      expect(find.text('Caffeine'), findsNothing, reason: 'wiped before');
    });

    // UC-09 on the device (docs/adr/0063-reminder-screens.md): the real
    // database, plan and plugin. What is pending is read from the plugin's own
    // list, not from the alarms of Android: the wipe above and the reminder
    // that comes on show below prove those. The imported dose is long over, so
    // only the one logged here has an alert.
    testWidgets('a dose gets its redose alert, until all is turned off', (
      tester,
    ) async {
      final notifications = PluginLocalNotifications();
      // Without the permission the switch would open the system's question.
      if (!await waitUntilAllowed(notifications.isAllowed)) {
        markTestSkipped('the app may not post notifications here');
        return;
      }
      addTearDown(notifications.cancelAll);
      // The app plans in the background, so a frame alone does not wait.
      Future<void> waitForPending(int count) async {
        final waited = Stopwatch()..start();
        while ((await notifications.pendingIds()).length != count) {
          expect(
            waited.elapsed,
            lessThan(const Duration(seconds: 60)),
            reason: 'the system never had $count pending',
          );
          await tester.pump(const Duration(milliseconds: 100));
        }
      }

      await launchApp(tester);
      await pumpUntilFound(tester, find.byType(JournalScreen));
      final l10n = AppLocalizations.of(
        tester.element(find.byType(JournalScreen)),
      );
      Future<void> openTab(String label) => tapVisible(
        tester,
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text(label),
        ),
      );
      final screen = find.byType(RemindersScreen);
      final redose = find.widgetWithText(
        SwitchListTile,
        l10n.remindersRedoseSwitch,
      );
      bool isOn() => tester.widget<SwitchListTile>(redose).value;

      await openTab(l10n.settingsTab);
      final settings = find.byType(SettingsScreen);
      await pumpUntilFound(tester, settings);
      final row = find.text(l10n.settingsRemindersTitle);
      await scrollToIn(tester, row, screen: settings);
      await tester.tap(row);
      await pumpUntilFound(tester, redose);
      await tapVisible(tester, redose);
      await pollUntil(tester, isOn, description: 'the alert to be on');

      await openTab(l10n.journalTab);
      await pumpUntilFound(tester, find.byType(JournalScreen).hitTestable());
      expect(await notifications.pendingIds(), isEmpty);
      await logCatalogDose(tester, l10n, substance: 'Caffeine', dose: '100');
      await waitForPending(1);
      await pollUntilSnackBarGone(tester, l10n.logSaved);

      await openTab(l10n.settingsTab);
      await pumpUntilFound(tester, screen.hitTestable());
      final allOff = find.text(l10n.remindersAllOff);
      await scrollToIn(tester, allOff, screen: screen);
      await tester.tap(allOff);
      await pollUntilFound(tester, find.text(l10n.remindersAllOffDone));
      await waitForPending(0);
      await scrollToIn(tester, redose, screen: screen, delta: -200);
      expect(isOn(), isFalse);
    }, skip: !Platform.isAndroid);
  });

  // One file on purpose: every integration test file is a separate build and
  // launch on the device. The channel is registered by AppDelegate.swift.
  group('backup exclusion through the real iOS channel', () {
    // The app container holds tmp/ (the system temporary directory) next to
    // Library/Application Support.
    final applicationSupport = Directory.fromUri(
      Directory.systemTemp.absolute.uri.resolveUri(
        Uri(path: '../Library/Application Support/'),
      ),
    );
    final directory = Directory(
      '${applicationSupport.path}integration-test/backup',
    );
    final exclusion = BackupExclusion.forPlatform();

    tearDown(() async {
      final created = directory.parent;
      if (created.existsSync()) await created.delete(recursive: true);
    });

    testWidgets('creates, excludes and reads back a directory', (_) async {
      await exclusion.ensureExcluded(directory);

      expect(directory.existsSync(), isTrue);
      expect(await exclusion.isExcluded(directory), isTrue);
    });

    testWidgets('refuses a directory outside Application Support', (_) async {
      final outside = Directory('${Directory.systemTemp.path}/backup-test');

      await expectLater(
        exclusion.ensureExcluded(outside),
        throwsA(
          isA<BackupExclusionException>().having(
            (e) => e.failure,
            'failure',
            BackupExclusionFailure.outsideApplicationSupport,
          ),
        ),
      );
      expect(outside.existsSync(), isFalse);
    });
  }, skip: !Platform.isIOS);

  // In SurfaceStore.kt (docs/adr/0058-android-widget.md).
  group('the file of the widgets through the real Android channel', () {
    testWidgets('is written and deleted, without a widget placed', (_) async {
      final store = SurfaceStore.forPlatform();
      const content = NothingActive();
      final support = await getApplicationSupportDirectory();
      final directory = Directory('${support.path}/surfaces');
      addTearDown(store.delete);

      await store.write(content);
      final files = directory.listSync().cast<File>();
      expect(files.single.path, endsWith('/content.json'));
      expect(files.single.readAsBytesSync(), encodeSurfaceContent(content));

      expect(await store.delete(), SurfaceDeletion.done);
      expect(directory.existsSync(), isFalse);
      expect(await store.widgets(), (
        widgets: WidgetPresence.none,
        hasFile: false,
      ));
    });
  }, skip: !Platform.isAndroid);

  // The plugin and the system together (docs/adr/0055-notification-delivery.md):
  // only the list of the system says that a reminder is on show. In CI
  // tool/android-integration-test.sh grants the permission and says so here.
  group('the reminders through the real Android plugin', () {
    final notifications = PluginLocalNotifications();
    final plugin = FlutterLocalNotificationsPlugin();

    LocalNotification reminder(int id) => LocalNotification(
      id: id,
      title: 'Reminder',
      body: 'planted text $id',
      channelName: 'Reminders',
    );

    Future<ActiveNotification?> listed(int id) async =>
        (await plugin.getActiveNotifications())
            .where((one) => one.id == id && one.tag == null)
            .firstOrNull;

    // With nothing on show and no channel, as after an installation.
    Future<bool> isAllowed() async {
      await notifications.cancelAll();
      final android = plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >()!;
      await android.deleteNotificationChannel(channelId: 'reminders');
      final channels = (await android.getNotificationChannels())!;
      expect(channels.map((one) => one.id), isNot(contains('reminders')));
      if (await waitUntilAllowed(notifications.isAllowed)) return true;
      markTestSkipped('the app may not post notifications here');
      return false;
    }

    Future<ActiveNotification> waitFor(int id, Duration limit) async {
      final waited = Stopwatch()..start();
      while (true) {
        final shown = await listed(id);
        if (shown != null) return shown;
        expect(
          waited.elapsed,
          lessThan(limit),
          reason: 'the system never listed the reminder',
        );
        await Future<void>.delayed(const Duration(milliseconds: 250));
      }
    }

    testWidgets('one is on show', (_) async {
      addTearDown(notifications.cancelAll);
      if (!await isAllowed()) return;
      await notifications.show(reminder(7));
      final shown = await waitFor(7, const Duration(seconds: 10));
      expect(
        (shown.channelId, shown.title, shown.body),
        ('reminders', 'Reminder', 'planted text 7'),
      );
    });

    testWidgets('hidden names clear the channel, and a wipe deletes it', (
      _,
    ) async {
      addTearDown(notifications.cancelAll);
      final support = await getApplicationSupportDirectory();
      final note = File('${support.path}/named-channels/reminders');
      Future<bool> hasChannel() async =>
          (await plugin
                  .resolvePlatformSpecificImplementation<
                    AndroidFlutterLocalNotificationsPlugin
                  >()!
                  .getNotificationChannels())!
              .any((one) => one.id == 'reminders');
      // A test before this one may have given a name, and turning everything
      // off keeps the note of it.
      await notifications.cancelAll(forWipe: true);
      if (!await isAllowed()) return;
      final at = DateTime.now().add(const Duration(days: 1));
      await notifications.schedule(reminder(7), at);
      expect((await hasChannel(), note.existsSync()), (true, false));

      // The channel is there again at once. That it was deleted shows in the
      // neutral one on show, which nothing else takes away. Before Android 12
      // (API 31) hiding leaves the channel alone, so that one stays.
      await notifications.show(reminder(8));
      await waitFor(8, const Duration(seconds: 10));
      const first = LocalNotifications.firstTellingId;
      await notifications.schedule(reminder(first), at);
      expect(note.existsSync(), isTrue);
      await notifications.cancelFrom(first);
      expect((await hasChannel(), note.existsSync()), (true, false));
      expect(await notifications.pendingIds(), {7});
      final api = await Process.run('getprop', ['ro.build.version.sdk']);
      final clearsWhenHidden =
          (int.tryParse('${api.stdout}'.trim()) ?? 31) >= 31;
      final waited = Stopwatch()..start();
      while (clearsWhenHidden && await listed(8) != null) {
        expect(
          waited.elapsed,
          lessThan(const Duration(seconds: 10)),
          reason: 'the channel was not deleted',
        );
        await Future<void>.delayed(const Duration(milliseconds: 250));
      }

      // Turning every reminder off is no wipe.
      await notifications.schedule(reminder(first), at);
      await notifications.cancelAll();
      expect((await hasChannel(), note.existsSync()), (true, true));
      await notifications.cancelAll(forWipe: true);
      expect((await hasChannel(), note.existsSync()), (false, false));
    });

    testWidgets('a scheduled one comes on show, never early', (_) async {
      addTearDown(notifications.cancelAll);
      if (!await isAllowed()) return;
      final at = DateTime.now().add(const Duration(seconds: 20));
      await notifications.schedule(reminder(8), at);
      expect(await notifications.pendingIds(), {8});
      expect(await listed(8), isNull);
      // The alarm is not exact, so the system may take its time.
      final shown = await waitFor(8, const Duration(minutes: 2));
      expect(DateTime.now().isBefore(at), isFalse);
      expect((shown.channelId, shown.body), ('reminders', 'planted text 8'));
      expect(await notifications.pendingIds(), isEmpty);
    });
  }, skip: !Platform.isAndroid);

  // In LiveDisplay.kt (docs/adr/0064-android-live-notification.md). Nothing is
  // shown where the app may not notify. In CI tool/android-integration-test.sh
  // grants that and says so here, so the refusals alone do not pass there.
  group('the live display through the real Android channel', () {
    final display = AndroidLiveDisplay();

    DateTime wholeNow() => DateTime.fromMillisecondsSinceEpoch(
      DateTime.now().millisecondsSinceEpoch,
      isUtc: true,
    );

    // What the system lists, by the tag that no reminder has.
    Future<List<ActiveNotification>> listed() async => [
      for (final one
          in await FlutterLocalNotificationsPlugin().getActiveNotifications())
        if (one.tag == 'live_display') one,
    ];

    Future<bool> isAllowed() async {
      expect(await display.end(), LiveDisplayResult.done);
      expect(await listed(), isEmpty);
      if (!await waitUntilAllowed(
        () async => await display.look() != LiveDisplayState.notAllowed,
      )) {
        return false;
      }
      expect(await display.look(), LiveDisplayState.nothing);
      return true;
    }

    testWidgets('is shown where it is allowed, changed, and ended', (_) async {
      addTearDown(display.end);
      final now = wholeNow();
      final named = ActiveWithNames(
        lastTakenAt: now.subtract(const Duration(hours: 1)),
        showUntil: now.add(const Duration(hours: 1)),
        substance: 'Caffeine',
        isEndKnown: true,
      );
      final unnamed = named.withoutNames;
      if (!await isAllowed()) {
        expect(await display.start(unnamed), LiveDisplayResult.notAllowed);
        expect(await display.update(unnamed), LiveDisplayResult.notAllowed);
        expect(await listed(), isEmpty);
        return;
      }

      expect(await display.update(named), LiveDisplayResult.gone);
      // An earlier journey can have left the note: it goes with the private
      // files, as in the wipe.
      final support = await getApplicationSupportDirectory();
      final note = File('${support.path}/named-channels/live_display');
      if (note.existsSync()) note.deleteSync();
      expect(note.existsSync(), isFalse);
      expect(await display.start(named), LiveDisplayResult.done);
      expect(await display.look(), LiveDisplayState.onShow);
      final shown = (await listed()).single;
      expect(
        (shown.id, shown.channelId, shown.title),
        (1000, 'live_display', 'Caffeine'),
      );
      // The system takes one away that it cannot draw, a moment later. The
      // emulator of CI is too narrow for the curve, so it draws text.
      await Future<void>.delayed(const Duration(seconds: 2));
      expect(await display.look(), LiveDisplayState.onShow);

      // The name goes at once when names are hidden, and from the history of
      // the system with its channel: the note that one was given goes last.
      expect(note.existsSync(), isTrue);
      expect(await display.update(unnamed), LiveDisplayResult.done);
      expect(note.existsSync(), isFalse);
      final hidden = (await listed()).single;
      expect('${hidden.title} ${hidden.body}', isNot(contains('Caffeine')));

      // The reminders leave it alone.
      await PluginLocalNotifications().cancelAll();
      expect(await display.look(), LiveDisplayState.onShow);
      expect(await listed(), hasLength(1));

      expect(await display.end(), LiveDisplayResult.done);
      expect(await listed(), isEmpty);
      expect(await display.look(), LiveDisplayState.nothing);
    });

    testWidgets('is taken away by the system at its end', (_) async {
      addTearDown(display.end);
      if (!await isAllowed()) return;
      final now = wholeNow();
      final content = ActiveWithoutNames(
        lastTakenAt: now.subtract(const Duration(hours: 1)),
        showUntil: now.add(const Duration(seconds: 8)),
      );
      expect(await display.start(content), LiveDisplayResult.done);
      expect(await listed(), hasLength(1));

      final waited = Stopwatch()..start();
      while ((await listed()).isNotEmpty) {
        expect(
          waited.elapsed,
          lessThan(const Duration(seconds: 40)),
          reason: 'still listed long after its end',
        );
        await Future<void>.delayed(const Duration(milliseconds: 250));
      }
      expect(DateTime.now().isBefore(content.showUntil), isFalse);
      expect(await display.look(), LiveDisplayState.nothing);

      // Whether the delete intent comes at the end too is for the record only
      // (ADR 0064): the answers do not depend on it.
      await Future<void>.delayed(const Duration(seconds: 1));
      final support = await getApplicationSupportDirectory();
      final mark = File('${support.path}/live-display');
      debugPrint(
        'live display: gone after ${waited.elapsedMilliseconds} ms, mark '
        '${mark.existsSync() ? mark.readAsLinesSync().first : 'missing'}',
      );
    });
  }, skip: !Platform.isAndroid);

  // Registered by AppDelegate.swift and PlatformChannels.kt
  // (docs/adr/0026-journal-data-layer.md).
  group('device time zone through the real channel', () {
    testWidgets('reports an IANA zone, not the fallback', (_) async {
      final zone = await MethodChannelDeviceTimeZone().current();

      expect(zone.isFallback, isFalse, reason: zone.id);
      initializeTimeZoneDatabase();
      expect(tz.timeZoneDatabase.locations.containsKey(zone.id), isTrue);
    });
  });
}
