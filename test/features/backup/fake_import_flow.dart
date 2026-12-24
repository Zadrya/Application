// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/core/platform/secure_screen.dart';
import 'package:zadrya/features/backup/application/import_flow.dart';
import 'package:zadrya/features/backup/domain/import_plan.dart';
import 'package:zadrya/features/backup/domain/import_replace.dart';
import 'package:zadrya/features/backup/domain/incoming_journal.dart';
import 'package:zadrya/features/backup/domain/plan_import.dart';
import 'package:zadrya/features/backup/domain/pwj/pwj_mapping.dart';
import 'package:zadrya/features/backup/presentation/import_screen.dart';
import 'package:zadrya/features/onboarding/application/app_database_provider.dart';
import 'package:zadrya/features/onboarding/application/launch_controller.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

import '../../pump_app.dart';
import '../onboarding/fake_initialization_ports.dart';
import '../settings/settings_test_support.dart';
import 'fake_export.dart';
import 'merge_cases.dart';

/// An import flow that shows what the test says and records what the screens
/// ask for.
class FakeImportFlow extends ImportFlow {
  /// Starts at [initial].
  new([this.initial = const ImportFlowIdle()]);

  /// The first state.
  final ImportFlowState initial;

  /// The calls so far, without arguments that have a list of their own.
  final calls = <String>[];

  /// The passwords tried.
  final passwords = <String>[];

  /// The answers given.
  final answers = <Set<String>>[];

  /// The previews confirmed.
  final confirmed = <ImportFlowPreview>[];

  /// The state after a cancel.
  ImportFlowState afterCancel = const ImportFlowIdle();

  /// Holds a cancel until it completes.
  Completer<void>? cancelling;

  /// How often the import was cancelled.
  int get cancels => calls.where((call) => call == 'cancel').length;

  @override
  ImportFlowState build() => initial;

  /// Moves to [next].
  // ignore: use_setters_to_change_properties
  void show(ImportFlowState next) => state = next;

  @override
  Future<void> pick() async => calls.add('pick');

  @override
  Future<void> submitPassword(String password) async {
    passwords.add(password);
    state = const ImportFlowDecrypting();
  }

  @override
  Future<void> choose(ImportMode mode) async =>
      calls.add('choose ${mode.name}');

  @override
  Future<void> answer(ImportFlowPreview seen, Set<String> taken) async {
    expect(seen, same(state));
    answers.add(taken);
  }

  @override
  Future<void> confirm(ImportFlowPreview seen, ImportWording wording) async {
    expect(seen, same(state));
    confirmed.add(seen);
  }

  @override
  Future<void> cancel() async {
    calls.add('cancel');
    await cancelling?.future;
    if (ref.mounted) state = afterCancel;
  }
}

/// Opens Settings > Import over [flow] and [db].
Future<void> openImport(
  WidgetTester tester, {
  required AppDatabase db,
  required ImportFlow flow,
  required FakeSecureScreen secure,
  Locale locale = const Locale('en', 'US'),
  Brightness brightness = Brightness.dark,
  double textScale = 1,
  bool settle = true,
}) async {
  await pumpAppWithDatabase(
    tester,
    db: db,
    locale: locale,
    brightness: brightness,
    textScale: textScale,
    overrides: [
      importFlowProvider.overrideWith(() => flow),
      secureScreenProvider.overrideWithValue(secure),
    ],
  );
  GoRouter.of(tester.element(find.byType(NavigationBar)))
      .go('/settings/import');
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await passTransition(tester);
  }
  expect(find.byType(ImportScreen), findsOneWidget);
}

/// Opens the import of the first launch over [flow]: through the welcome
/// screen, with the launch on [ports], up to the choice's button.
///
/// The journal is read from [db]. Without it, reading it fails until the
/// launch is ready, as in the app.
Future<void> openOnboardingImport(
  WidgetTester tester, {
  required AppDatabase? db,
  required ImportFlow flow,
  FakeSecureScreen? secure,
  FakeInitializationPorts? ports,
  Locale locale = const Locale('en', 'US'),
  Brightness brightness = Brightness.dark,
  double textScale = 1,
}) async {
  final launch = ports ?? FakeInitializationPorts(FakeDevice());
  final overrides = [
    importFlowProvider.overrideWith(() => flow),
    secureScreenProvider.overrideWithValue(secure ?? FakeSecureScreen()),
  ];
  if (db == null) {
    await pumpApp(
      tester,
      locale: locale,
      brightness: brightness,
      textScale: textScale,
      ports: launch,
      overrides: overrides,
    );
  } else {
    await pumpAppWithDatabase(
      tester,
      db: db,
      locale: locale,
      brightness: brightness,
      textScale: textScale,
      ports: launch,
      overrides: overrides,
    );
  }
  final l10n = await AppLocalizations.delegate.load(locale);
  for (final label in [
    l10n.ageConfirmation,
    l10n.welcomeContinue,
    l10n.onboardingImportAction,
  ]) {
    await tester.ensureVisible(find.text(label));
    await tester.pumpAndSettle();
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
  }
  expect(find.byType(ImportScreen), findsOneWidget);
}

/// Commits the import of the first launch, as [ImportFlow] does: the summary,
/// then the end of the launch.
Future<void> commitOnboardingImport(
  ProviderContainer container, {
  Json file = fileJournal,
}) => container.read(launchControllerProvider.notifier).finishWithImport((
  markDone,
) async {
  await markDone();
  container
      .read(lastOnboardingImportProvider.notifier)
      .tell(ImportSummary.of(planOf(file: file)));
  return true;
});

/// Runs [action], which moves the launch to the tabs, with real time, and lets
/// the reads that begin then end there too.
///
/// A read that waits for its turn when `runAsync` returns belongs to a clock
/// that stands still from then on. It keeps the database, so every read of the
/// screens waits for ever, and so does closing the database in the teardown.
Future<void> launchInRealTime(
  WidgetTester tester,
  ProviderContainer container,
  Future<void> Function() action,
) => tester.runAsync(() async {
  await action();
  final db = container.read(appDatabaseProvider);
  for (var n = 0; n < 5; n++) {
    await Future<void>.delayed(Duration.zero);
    await db.customSelect('SELECT 1').get();
  }
});

/// Lets a page finish its transition without settling, which a progress
/// indicator never does.
Future<void> passTransition(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
  await tester.pump(const Duration(seconds: 1));
}

/// The plan of merging [file] into [device], or of replacing it; the JSON is
/// that of merge_cases.json.
ImportPlan planOf({
  required Json file,
  Json device = const {},
  ImportMode mode = ImportMode.merge,
  Set<String> taken = const {},
}) => planImport(
  mergeDocument(device),
  mergeIncoming({'file': file}),
  mode,
  taken: taken,
);

/// The plan of merging a PsychonautWiki Journal fixture into an empty journal.
/// [zoneIsFallback] says that the device's zone could not be read.
ImportPlan pwjPlan({
  String name = 'custom-units',
  bool zoneIsFallback = false,
  ImportMode mode = ImportMode.merge,
}) {
  final mapped = mapPwjFile(
    File('test/fixtures/backup/pwj/$name.json').readAsBytesSync(),
    zoneId: zoneIsFallback ? 'UTC' : 'Europe/Madrid',
    importedAt: DateTime.utc(2026, 12, 22),
    catalog: const MdmaCatalog(),
    zoneIsFallback: zoneIsFallback,
  );
  return planImport(
    mergeDocument(const {}),
    IncomingJournal.fromPwj((mapped as PwjMapped).journal),
    mode,
  );
}

/// The plan of a replace of a journal with rows nobody can read.
ImportPlan unreadablePlan() => planReplace(
  const {ImportRecordKind.experience: 3, ImportRecordKind.ingestion: 9},
  mergeIncoming(const {'file': fileJournal}),
  unreadable: const {ImportRecordKind.ingestion: 2},
  canExportFirst: false,
);

/// The plan of a replace of a journal whose rows can all be read but do not fit
/// together, so it cannot be exported.
ImportPlan unexportablePlan() => planReplace(
  const {ImportRecordKind.experience: 3, ImportRecordKind.ingestion: 9},
  mergeIncoming(const {'file': fileJournal}),
  canExportFirst: false,
);

/// A journal on the device.
const Json deviceJournal = {
  'experiences': [
    {
      'id': 'e1',
      'title': 'Concert',
      'ingestions': [
        {'id': 'i1'},
        {'id': 'i2', 'at': 30},
      ],
    },
  ],
};

/// A file with a dose of [deviceJournal], one that differs, and a new
/// experience with a rating and a note.
const Json fileJournal = {
  'experiences': [
    {
      'id': 'e1',
      'title': 'Concert',
      'ingestions': [
        {'id': 'i1'},
        {'id': 'i2', 'at': 30, 'dose': 50},
      ],
    },
    {
      'id': 'e2',
      'ingestions': [
        {'id': 'i3', 'at': 6000},
      ],
      'ratings': [
        {'id': 'r1', 'at': 6010, 'option': 'plus'},
      ],
      'notes': [
        {'id': 'n1', 'at': 6020, 'text': 'home'},
      ],
    },
  ],
  'reminders': [
    {'id': 'm1', 'enabled': true},
  ],
};

/// A file of Zadrya with settings, which a merge leaves out.
const Json fileWithSettings = {
  ...fileJournal,
  'settings': {'privacy.hideSubstanceNames': true},
};

/// Two planned doses, and a taken one that is equal to both in the file.
const Json plannedJournal = {
  'experiences': [
    {
      'id': 'e1',
      'ingestions': [
        {'id': 'i1', 'at': 0, 'planned': true},
        {'id': 'i2', 'at': 0, 'planned': true},
        {'id': 'i3', 'at': 5},
      ],
    },
  ],
};

/// [plannedJournal] with both planned doses taken five minutes later, the
/// second one by another route.
const Json takenJournal = {
  'experiences': [
    {
      'id': 'e1',
      'ingestions': [
        {'id': 'i1', 'at': 5},
        {'id': 'i2', 'at': 5, 'route': 'sublingual'},
      ],
    },
  ],
};

/// Two planned doses: one [similarJournal] has as a similar dose under another
/// id, and one it has with the same time and dose, which was logged by hand
/// here a few minutes later too.
const Json plannedSimilar = {
  'experiences': [
    {
      'id': 'e1',
      'ingestions': [
        {'id': 'i1', 'at': 0, 'planned': true},
        {'id': 'i2', 'at': 300, 'planned': true},
        {'id': 'i3', 'at': 304},
      ],
    },
  ],
};

/// See [plannedSimilar].
const Json similarJournal = {
  'experiences': [
    {
      'id': 'e2',
      'ingestions': [
        {'id': 'i4', 'at': 20, 'dose': 110, 'route': 'sublingual'},
        {'id': 'i5', 'at': 300},
      ],
    },
  ],
};

/// One planned dose with [notes], which [takenNotes] has as taken.
Json plannedNotes(String notes) => {
  'experiences': [
    {
      'id': 'e1',
      'ingestions': [
        {'id': 'i1', 'planned': true, 'notes': notes},
      ],
    },
  ],
};

/// See [plannedNotes].
const Json takenNotes = {
  'experiences': [
    {
      'id': 'e1',
      'ingestions': [
        {'id': 'i1'},
      ],
    },
  ],
};

/// One planned dose, whose version in [allDiffersFile] differs in every field.
const Json allDiffersHere = {
  'customUnits': [
    {'id': 'u1', 'name': 'Blue pill', 'unit': 'pill', 'perUnit': 80},
  ],
  'experiences': [
    {
      'id': 'e1',
      'ingestions': [
        {
          'id': 'i1',
          'substance': 'MDMA',
          'dose': 1,
          'units': 'mg',
          'unit': 'u1',
          'at': 0,
          'end': 10,
          'stomach': 'empty',
          'notes': 'with Ana',
          'planned': true,
        },
      ],
    },
  ],
};

/// See [allDiffersHere].
const Json allDiffersFile = {
  'experiences': [
    {
      'id': 'e1',
      'ingestions': [
        {
          'id': 'i1',
          'substance': 'MDMA',
          'dose': 120,
          'units': 'mg',
          'estimate': true,
          'deviation': 10,
          'route': 'rectal',
          'at': 45,
          'end': 60,
          'stomach': 'half_full',
          'who': 'Ana',
          'zone': 'Asia/Tokyo',
          'notes': 'at home',
        },
      ],
    },
  ],
};
