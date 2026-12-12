// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/core/time/clock.dart';
import 'package:zadrya/features/dataset/application/dataset_update.dart';
import 'package:zadrya/features/dataset/data/dataset_download_client.dart';
import 'package:zadrya/features/dataset/data/dataset_file_store.dart';
import 'package:zadrya/features/dataset/data/dataset_repository.dart';
import 'package:zadrya/features/dataset/domain/release_verifier.dart';
import 'package:zadrya/features/dataset/domain/semantic_version.dart';

import '../../journal/data/journal_test_support.dart';
import '../data/dataset_download_client_test.dart' show FakeGitHub;
import '../domain/release_builder.dart';
import '../domain/signing_helpers.dart';

const releases = 'https://github.com/Zadrya/Data/releases';
const assets = 'https://release-assets.githubusercontent.com/files';

/// Serves [files] as the latest release tagged [tag], each through one
/// redirect to the asset host, as GitHub does.
void serveLatest(FakeGitHub github, String tag, ReleaseFiles files) {
  github.redirect('$releases/latest', '$releases/tag/$tag');
  for (final (name, bytes) in [
    ('substances.json', files.substances),
    ('substances.json.sig', files.signature),
    ('manifest.json', files.manifest),
  ]) {
    github
      ..redirect('$releases/download/$tag/$name', '$assets/$tag/$name')
      ..serve('$assets/$tag/$name', bytes);
  }
}

void main() {
  final schemas = vendoredSchemas();
  final bundledBytes = File('assets/dataset/substances.json').readAsBytesSync();
  late TestSigner signer;
  late AppDatabase db;
  late Directory temp;
  late DatasetRepository repository;
  late FakeGitHub github;
  late FixedClock clock;

  setUpAll(() async => signer = await TestSigner.generate('current'));

  setUp(() async {
    db = openTestDatabase();
    temp = Directory.systemTemp.createTempSync('dataset_update');
    clock = FixedClock(DateTime.utc(2026, 12, 12, 9));
    repository = DatasetRepository(
      database: db,
      store: DatasetFileStore(Directory('${temp.path}/dataset')),
      bundledBytes: () async => bundledBytes,
      schemas: schemas,
      pinnedKeys: [signer.pinned],
      appVersion: const SemanticVersion(0, 1, 0),
      clock: clock.now,
    );
    await repository.loadActive();
    github = FakeGitHub();
  });

  tearDown(() async {
    await db.close();
    temp.deleteSync(recursive: true);
  });

  DatasetUpdater updater({Duration timeout = const Duration(seconds: 5)}) =>
      DatasetUpdater(
        client: DatasetDownloadClient(github.client, timeout: timeout),
        repository: repository,
        clock: clock,
      );

  Uint8List dataset(String version, {String schema = '1.0.0'}) =>
      encode(minimalDataset(datasetVersion: version, schemaVersion: schema));

  Future<ReleaseFiles> release(
    String version, {
    String schema = '1.0.0',
    String minAppVersion = '0.1.0',
  }) => signedRelease(
    signer,
    dataset(version, schema: schema),
    minAppVersion: minAppVersion,
  );

  Future<int?> lastCheck() async => (await repository.state())?.lastCheckAt;

  Set<String> hosts() => github.requests.map((r) => r.url.host).toSet();

  void expectOnlyAllowedHosts() => expect(
    hosts().difference({
      'github.com',
      'release-assets.githubusercontent.com',
      'objects.githubusercontent.com',
    }),
    isEmpty,
  );

  test('installs a newer signed release, through the allowed hosts', () async {
    serveLatest(github, 'dataset-v1.0.1', await release('1.0.1'));
    final phases = <UpdatePhase>[];
    final result = await updater().check(onPhase: phases.add);

    expect(
      result,
      const UpdateCheckResult(
        UpdateCheckOutcome.installed,
        version: SemanticVersion(1, 0, 1),
      ),
    );
    expect(phases, [
      UpdatePhase.checking,
      UpdatePhase.downloading,
      UpdatePhase.verifying,
    ]);
    final row = (await repository.state())!;
    expect(row.source, 'downloaded');
    expect(row.activeVersion, '1.0.1');
    expect(row.lastCheckAt, clock.now().millisecondsSinceEpoch);
    expectOnlyAllowedHosts();
    // The manifest is read before the dataset.
    final names = github.requests
        .where((r) => r.url.host == 'github.com')
        .map((r) => r.url.pathSegments.last)
        .toList();
    expect(names, [
      'latest',
      'manifest.json',
      'substances.json',
      'substances.json.sig',
    ]);
  });

  test('the active version is up to date after one request', () async {
    serveLatest(github, 'dataset-v1.0.0', await release('1.0.0'));
    final result = await updater().check();
    expect(result.outcome, UpdateCheckOutcome.upToDate);
    expect(github.requests, hasLength(1));
    expect(await lastCheck(), clock.now().millisecondsSinceEpoch);
    expect((await repository.state())!.source, 'bundled');
  });

  test('records the check before the first request', () async {
    int? recordedAtRequest;
    github.routes['$releases/latest'] = () async {
      recordedAtRequest = await lastCheck();
      throw const SocketException('offline');
    };
    final result = await updater().check();
    expect(result.outcome, UpdateCheckOutcome.offline);
    expect(recordedAtRequest, clock.now().millisecondsSinceEpoch);
  });

  test('sends nothing when the check cannot be recorded', () async {
    await db.delete(db.datasetStates).go();
    final result = await updater().check();
    expect(result.outcome, UpdateCheckOutcome.storageFailed);
    expect(github.requests, isEmpty);
  });

  group('outcomes', () {
    Future<void> expectOutcome(UpdateCheckOutcome outcome) async {
      final before = await repository.state();
      final result = await updater(timeout: const Duration(milliseconds: 200))
          .check();
      expect(result.outcome, outcome);
      final after = (await repository.state())!;
      // Nothing changes but the time of the check.
      expect(after.source, before!.source);
      expect(after.sha256, before.sha256);
      expect(after.activeVersion, before.activeVersion);
      expect(after.lastCheckAt, clock.now().millisecondsSinceEpoch);
      expectOnlyAllowedHosts();
    }

    test('no network', () async {
      github.routes['$releases/latest'] = () async =>
          throw const SocketException('no route to host');
      await expectOutcome(UpdateCheckOutcome.offline);
    });

    test('an error status', () async {
      // Nothing is routed: every answer is 404.
      await expectOutcome(UpdateCheckOutcome.unexpectedResponse);
    });

    test('a server error on the dataset', () async {
      serveLatest(github, 'dataset-v1.0.1', await release('1.0.1'));
      github.routes['$assets/dataset-v1.0.1/substances.json'] = () async =>
          http.StreamedResponse(const Stream.empty(), 503);
      await expectOutcome(UpdateCheckOutcome.offline);
    });

    test('a timeout', () async {
      serveLatest(github, 'dataset-v1.0.1', await release('1.0.1'));
      github.routes['$assets/dataset-v1.0.1/substances.json'] = () =>
          Completer<http.StreamedResponse>().future;
      await expectOutcome(UpdateCheckOutcome.offline);
    });

    test('a bad signature', () async {
      final files = await release('1.0.1');
      final other = await release('1.0.2');
      serveLatest(
        github,
        'dataset-v1.0.1',
        ReleaseFiles(
          substances: files.substances,
          signature: other.signature,
          manifest: files.manifest,
        ),
      );
      await expectOutcome(UpdateCheckOutcome.notVerified);
    });

    test('a tampered hash', () async {
      final files = await release('1.0.1');
      final tampered = Uint8List.fromList(files.substances)
        ..[files.substances.length - 2] ^= 0x20;
      serveLatest(
        github,
        'dataset-v1.0.1',
        ReleaseFiles(
          substances: tampered,
          signature: files.signature,
          manifest: files.manifest,
        ),
      );
      await expectOutcome(UpdateCheckOutcome.notVerified);
    });

    test('a tag that names another version than its files', () async {
      serveLatest(github, 'dataset-v1.0.2', await release('1.0.1'));
      await expectOutcome(UpdateCheckOutcome.notVerified);
    });

    test('a future schema is refused from the manifest alone', () async {
      serveLatest(
        github,
        'dataset-v1.0.1',
        await release('1.0.1', schema: '2.0.0'),
      );
      await expectOutcome(UpdateCheckOutcome.incompatible);
      expect(
        github.requests.map((r) => r.url.pathSegments.last),
        isNot(contains('substances.json')),
      );
    });

    test('a newer schema minor', () async {
      serveLatest(
        github,
        'dataset-v1.0.1',
        await release('1.0.1', schema: '1.1.0'),
      );
      await expectOutcome(UpdateCheckOutcome.incompatible);
    });

    test('a release for a newer app', () async {
      serveLatest(
        github,
        'dataset-v1.0.1',
        await release('1.0.1', minAppVersion: '9.0.0'),
      );
      await expectOutcome(UpdateCheckOutcome.incompatible);
    });

    test('a manifest that is not JSON', () async {
      final files = await release('1.0.1');
      serveLatest(
        github,
        'dataset-v1.0.1',
        ReleaseFiles(
          substances: files.substances,
          signature: files.signature,
          manifest: Uint8List.fromList('<html>'.codeUnits),
        ),
      );
      await expectOutcome(UpdateCheckOutcome.notVerified);
    });

    test('a dataset over its cap', () async {
      serveLatest(github, 'dataset-v1.0.1', await release('1.0.1'));
      github.serve(
        '$assets/dataset-v1.0.1/substances.json',
        Uint8List(16 * 1024 * 1024 + 1),
      );
      await expectOutcome(UpdateCheckOutcome.tooLarge);
    });

    test('a redirect off the allowed list', () async {
      serveLatest(github, 'dataset-v1.0.1', await release('1.0.1'));
      github.redirect(
        '$releases/download/dataset-v1.0.1/manifest.json',
        'https://evil.example/manifest.json',
      );
      await expectOutcome(UpdateCheckOutcome.unexpectedResponse);
      expect(hosts(), isNot(contains('evil.example')));
    });

    test('a latest release that is not a dataset tag', () async {
      github.redirect('$releases/latest', '$releases/tag/v2');
      await expectOutcome(UpdateCheckOutcome.unexpectedResponse);
    });

    test('a download that cannot be stored', () async {
      serveLatest(github, 'dataset-v1.0.1', await release('1.0.1'));
      // A file where the store's directory should be.
      File('${temp.path}/dataset').writeAsStringSync('in the way');
      await expectOutcome(UpdateCheckOutcome.storageFailed);
    });
  });

  test('cancelled while the dataset downloads', () async {
    serveLatest(github, 'dataset-v1.0.1', await release('1.0.1'));
    final cancellation = DownloadCancellation();
    final body = StreamController<List<int>>();
    // The user cancels once the dataset has started to arrive.
    body.onListen = () {
      body.add([0x7b]);
      cancellation.cancel();
    };
    github.routes['$assets/dataset-v1.0.1/substances.json'] = () async =>
        http.StreamedResponse(body.stream, 200);
    final phases = <UpdatePhase>[];
    final result = await updater().check(
      cancellation: cancellation,
      onPhase: phases.add,
    );
    expect(result.outcome, UpdateCheckOutcome.cancelled);
    expect(phases, isNot(contains(UpdatePhase.verifying)));
    expect((await repository.state())!.source, 'bundled');
    expect(
      github.requests.map((r) => r.url.pathSegments.last),
      isNot(contains('substances.json.sig')),
    );
  });

  test('cancelled before the dataset is requested', () async {
    serveLatest(github, 'dataset-v1.0.1', await release('1.0.1'));
    final cancellation = DownloadCancellation();
    final result = await updater().check(
      cancellation: cancellation,
      onPhase: (phase) {
        if (phase == UpdatePhase.downloading) cancellation.cancel();
      },
    );
    expect(result.outcome, UpdateCheckOutcome.cancelled);
    expect(
      github.requests.map((r) => r.url.pathSegments.last),
      isNot(contains('substances.json')),
    );
  });
}
