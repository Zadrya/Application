// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/core/time/clock.dart';
import 'package:zadrya/core/time/time_providers.dart';
import 'package:zadrya/features/dataset/application/dataset_settings.dart';
import 'package:zadrya/features/dataset/application/dataset_update.dart';
import 'package:zadrya/features/dataset/data/dataset_download_client.dart';
import 'package:zadrya/features/dataset/data/dataset_file_store.dart';
import 'package:zadrya/features/dataset/data/dataset_http_client.dart';
import 'package:zadrya/features/dataset/data/dataset_repository.dart';
import 'package:zadrya/features/dataset/domain/semantic_version.dart';
import 'package:zadrya/features/onboarding/application/app_database_provider.dart';
import 'package:zadrya/features/settings/presentation/settings_screen.dart';

import '../../../pump_app.dart';
import '../../journal/data/journal_test_support.dart';
import '../../settings/settings_test_support.dart';
import '../data/fake_github.dart';
import '../domain/release_builder.dart';
import '../domain/signing_helpers.dart';

/// The hosts the app may ever contact (docs/SPEC.md, Non-functional
/// requirements: Privacy).
const allowedHosts = {
  'github.com',
  'objects.githubusercontent.com',
  'release-assets.githubusercontent.com',
};

/// Counts the dart:io HTTP clients that Dart code creates while it is
/// installed, by the app's factory or not: an image that downloads builds its
/// own. Raw sockets and native code do not pass through it.
final class RecordingHttp extends HttpOverrides {
  /// How many clients were created.
  int created = 0;

  @override
  HttpClient createHttpClient(SecurityContext? context) {
    created++;
    return super.createHttpClient(context);
  }
}

/// The run-time part of the tests against traffic of
/// docs/adr/0046-dataset-update-flow.md: the app starts on the real dataset
/// repository and settings over a test database, with a spied HTTP client in
/// place of the one its factory builds, and opens Settings. Other screens,
/// raw sockets, native code and dependencies are outside what it proves.
void main() {
  final schemas = vendoredSchemas();
  final bundledBytes = File('assets/dataset/substances.json').readAsBytesSync();
  late TestSigner signer;
  late AppDatabase db;
  late Directory temp;
  late DatasetRepository repository;
  late FakeGitHub github;
  late int clientsBuilt;
  late RecordingHttp http;
  final clock = FixedClock(DateTime.utc(2026, 12, 12, 9));

  setUpAll(() async => signer = await TestSigner.generate('current'));

  setUp(() {
    db = openTestDatabase();
    temp = Directory.systemTemp.createTempSync('network_privacy');
    repository = DatasetRepository(
      database: db,
      store: DatasetFileStore(Directory('${temp.path}/dataset')),
      bundledBytes: () async => bundledBytes,
      schemas: schemas,
      pinnedKeys: [signer.pinned],
      appVersion: const SemanticVersion(0, 1, 0),
      clock: clock.now,
    );
    github = FakeGitHub();
    clientsBuilt = 0;
    http = RecordingHttp();
  });

  tearDown(() async {
    await db.close();
    temp.deleteSync(recursive: true);
  });

  /// Records the bundled dataset as the start does, stores the switch as
  /// [json] (nothing when null) and the last check, and serves a newer
  /// release, so that any check would find something to download.
  Future<void> prepare(
    WidgetTester tester, {
    String? json,
    DateTime? lastCheckAt,
  }) async {
    await tester.runAsync(() async {
      await repository.loadActive();
      if (json != null) await storeSetting(db, 'dataset.updates.enabled', json);
      if (lastCheckAt != null) {
        await (db.update(db.datasetStates)..where((s) => s.id.equals(1))).write(
          DatasetStatesCompanion(
            lastCheckAt: Value(lastCheckAt.millisecondsSinceEpoch),
          ),
        );
      }
      serveLatest(
        github,
        'dataset-v1.0.1',
        await signedRelease(
          signer,
          encode(minimalDataset(datasetVersion: '1.0.1')),
        ),
      );
    });
  }

  /// Pumps until [done] holds. A check reads and writes real files, which
  /// complete outside fake time, and its progress bar never settles.
  Future<void> pumpUntil(WidgetTester tester, bool Function() done) async {
    for (var tries = 0; tries < 500; tries++) {
      await tester.pump(const Duration(milliseconds: 20));
      if (done()) return;
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
    }
    fail('the app never reached the expected state');
  }

  /// Starts the app, until its tabs are on screen.
  Future<void> startApp(WidgetTester tester) async {
    final previous = HttpOverrides.current;
    HttpOverrides.global = http;
    addTearDown(() => HttpOverrides.global = previous);
    await pumpApp(
      tester,
      settle: false,
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        datasetRepositoryProvider.overrideWithValue(repository),
        clockProvider.overrideWithValue(clock),
        datasetDownloadClientFactoryProvider.overrideWithValue(() {
          clientsBuilt++;
          return DatasetDownloadClient(github.client);
        }),
      ],
    );
    await pumpUntil(
      tester,
      () => find.byType(NavigationBar).evaluate().isNotEmpty,
    );
  }

  /// Starts the app and opens Settings; [whenStarted] runs in between.
  Future<void> startAndOpenSettings(
    WidgetTester tester, {
    Future<void> Function()? whenStarted,
  }) async {
    await startApp(tester);
    await whenStarted?.call();
    await tester.pumpAndSettle();
    GoRouter.of(tester.element(find.byType(NavigationBar))).go('/settings');
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byIcon(Icons.restore),
      200,
      scrollable: find
          .descendant(
            of: find.byType(SettingsScreen),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
  }

  group('zero requests', () {
    for (final (name, json, lastCheck) in [
      ('with the switch absent', null, null),
      ('with the switch off', 'false', null),
      ('with an invalid switch value', '"on"', null),
      (
        'with the switch on and a check not due',
        'true',
        DateTime.utc(2026, 12, 10),
      ),
    ]) {
      appTest(name, (tester) async {
        await prepare(tester, json: json, lastCheckAt: lastCheck);
        await startAndOpenSettings(tester);
        // Real time too, so that a request that waited on I/O would show.
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await tester.pumpAndSettle();

        expect(find.byType(SettingsScreen), findsOneWidget);
        expect(clientsBuilt, 0, reason: 'no HTTP client is even built');
        expect(http.created, 0, reason: 'by other Dart code either');
        // The recorder does see a client, the app's own included.
        createDatasetHttpClient().close();
        expect(http.created, 1);
        expect(github.requests, isEmpty);
      });
    }
  });

  appTest('with the switch on and a check due, the start-up check asks only '
      'the allowed hosts', (tester) async {
    await prepare(tester, json: 'true', lastCheckAt: DateTime.utc(2026, 12));
    await startAndOpenSettings(
      tester,
      // It tells the new dataset without blocking the tabs.
      whenStarted: () => pumpUntil(
        tester,
        () => find.text('New substance data is ready.').evaluate().isNotEmpty,
      ),
    );

    expect(clientsBuilt, 1);
    // The latest release, then three files through one redirect each.
    expect(github.requests, hasLength(7));
    expect(
      github.requests.map((r) => r.url.host).toSet().difference(allowedHosts),
      isEmpty,
    );
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.textContaining('1.0.1 is ready'), findsOneWidget);
  });

  appTest('turning the switch off in Settings ends the start-up check: no '
      'request follows', (tester) async {
    await prepare(tester, json: 'true');
    const latest = 'https://github.com/Zadrya/Data/releases/latest';
    final answer = github.routes[latest]!;
    final hold = Completer<void>();
    github.routes[latest] = () async {
      await hold.future;
      return await answer();
    };
    await startApp(tester);
    await pumpUntil(tester, () => github.requests.isNotEmpty);
    GoRouter.of(tester.element(find.byType(NavigationBar))).go('/settings');
    final tile = find.widgetWithText(SwitchListTile, 'Automatic update checks');
    await pumpUntil(
      tester,
      () => find.byType(SettingsScreen).evaluate().isNotEmpty,
    );
    final position = tester
        .state<ScrollableState>(
          find
              .descendant(
                of: find.byType(SettingsScreen),
                matching: find.byType(Scrollable),
              )
              .first,
        )
        .position;
    await pumpUntil(tester, () {
      if (tile.evaluate().isNotEmpty) return true;
      position.jumpTo(position.pixels + 100);
      return false;
    });
    await tester.ensureVisible(tile);
    await pumpUntil(
      tester,
      () => tester.widget<SwitchListTile>(tile).onChanged != null,
    );
    expect(tester.widget<SwitchListTile>(tile).value, isTrue);

    await tester.tap(tile);
    hold.complete();
    await pumpUntil(tester, () => !tester.widget<SwitchListTile>(tile).value);
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pumpAndSettle();

    expect(github.requests, hasLength(1));
    expect(find.byType(LinearProgressIndicator), findsNothing);
    expect(
      (await tester.runAsync(repository.state))!.source,
      'bundled',
      reason: 'nothing was installed',
    );
  });

  appTest('a start-up check that fails says nothing', (tester) async {
    await prepare(tester, json: 'true');
    github.routes.clear();
    await startAndOpenSettings(
      tester,
      whenStarted: () => pumpUntil(tester, () => github.requests.isNotEmpty),
    );

    expect(clientsBuilt, 1);
    expect(find.byType(SnackBar), findsNothing);
    expect(find.textContaining('GitHub answered'), findsNothing);
    expect(find.textContaining('GitHub could not'), findsNothing);
  });

  appTest('"Check now" asks only the allowed hosts', (tester) async {
    await prepare(tester, json: 'false');
    await startAndOpenSettings(tester);
    expect(github.requests, isEmpty);

    await tester.ensureVisible(find.text('Check now'));
    await tester.tap(find.text('Check now'));
    await pumpUntil(
      tester,
      () => find.byType(AlertDialog).evaluate().isNotEmpty,
    );

    expect(clientsBuilt, 1);
    expect(github.requests, hasLength(7));
    expect(
      github.requests.map((r) => r.url.host).toSet().difference(allowedHosts),
      isEmpty,
    );
    for (final request in github.requests) {
      expect(request.url.scheme, 'https');
      expect(request.url.hasQuery, isFalse);
      expect(request.headers, isEmpty);
    }

    // "Use now" loads the download again, verified, and puts it in use.
    await tester.pumpAndSettle();
    await tester.tap(find.text('Use now').last);
    await pumpUntil(
      tester,
      () =>
          find.text('The new substance data is in use.').evaluate().isNotEmpty,
    );
    await tester.pumpAndSettle();
    expect(find.text('Downloaded'), findsOneWidget);
    expect(find.text('1.0.1'), findsOneWidget);
  });
}
