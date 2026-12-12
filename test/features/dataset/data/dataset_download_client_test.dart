// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:zadrya/features/dataset/data/dataset_download_client.dart';

/// A fake GitHub: answers by URL, and records every request so the tests can
/// prove which hosts were contacted (docs/SPEC.md, "Non-functional
/// requirements": a spied HTTP client).
final class FakeGitHub {
  final requests = <http.BaseRequest>[];
  final routes = <String, Future<http.StreamedResponse> Function()>{};

  MockClient get client => MockClient.streaming((request, body) async {
    requests.add(request);
    final route = routes[request.url.toString()];
    if (route == null) return http.StreamedResponse(const Stream.empty(), 404);
    return await route();
  });

  void redirect(String from, String to, {int status = 302}) =>
      routes[from] = () async => http.StreamedResponse(
        const Stream.empty(),
        status,
        headers: {'location': to},
      );

  void serve(String url, List<int> bytes, {bool declareLength = true}) =>
      routes[url] = () async => http.StreamedResponse(
        Stream.fromIterable([bytes]),
        200,
        contentLength: declareLength ? bytes.length : null,
      );
}

void main() {
  const releases = 'https://github.com/Zadrya/Data/releases';
  const tag = 'dataset-v1.0.1';
  const assets = 'https://release-assets.githubusercontent.com/files';
  late FakeGitHub github;
  late DatasetDownloadClient client;

  setUp(() {
    github = FakeGitHub();
    client = DatasetDownloadClient(
      github.client,
      timeout: const Duration(milliseconds: 200),
      maxDatasetBytes: 100,
    );
  });

  void serveRelease({String host = assets}) {
    for (final (name, content) in [
      ('substances.json', '{"dataset": 1}'),
      ('substances.json.sig', 'signature\n'),
      ('manifest.json', '{"manifest": 1}'),
    ]) {
      github
        ..redirect('$releases/download/$tag/$name', '$host/$name')
        ..serve('$host/$name', utf8.encode(content));
    }
  }

  group('downloadRelease', () {
    test('takes one redirect to the release asset host', () async {
      serveRelease();
      final files = await client.downloadRelease(tag);
      expect(utf8.decode(files.substances), '{"dataset": 1}');
      expect(utf8.decode(files.signature), 'signature\n');
      expect(utf8.decode(files.manifest), '{"manifest": 1}');
      expect(github.requests.map((r) => r.url.host).toSet(), {
        'github.com',
        'release-assets.githubusercontent.com',
      });
      expect(github.requests.every((r) => !r.followRedirects), isTrue);
    });

    test('takes one redirect to the older asset host', () async {
      serveRelease(host: 'https://objects.githubusercontent.com/x');
      final files = await client.downloadRelease(tag);
      expect(utf8.decode(files.manifest), '{"manifest": 1}');
    });

    test('accepts an answer without a redirect', () async {
      github
        ..serve('$releases/download/$tag/substances.json', [1])
        ..serve('$releases/download/$tag/substances.json.sig', [2])
        ..serve('$releases/download/$tag/manifest.json', [3]);
      final files = await client.downloadRelease(tag);
      expect(files.substances, [1]);
    });

    test('refuses a host that is not allowed', () async {
      github.redirect(
        '$releases/download/$tag/substances.json',
        'https://evil.example/substances.json',
      );
      await expectLater(
        client.downloadRelease(tag),
        throwsA(isA<DisallowedHostException>()),
      );
      expect(github.requests.map((r) => r.url.host), ['github.com']);
    });

    for (final target in [
      'http://release-assets.githubusercontent.com/x',
      'https://release-assets.githubusercontent.com:8443/x',
      'https://user@release-assets.githubusercontent.com/x',
      'https://github.com/elsewhere',
      'https://release-assets.githubusercontent.com.evil.example/x',
    ]) {
      test('refuses a redirect to $target', () async {
        github.redirect('$releases/download/$tag/substances.json', target);
        await expectLater(
          client.downloadRelease(tag),
          throwsA(isA<DisallowedHostException>()),
        );
        expect(github.requests, hasLength(1));
      });
    }

    test('refuses a second redirect', () async {
      github
        ..redirect('$releases/download/$tag/substances.json', '$assets/a')
        ..redirect('$assets/a', '$assets/b', status: 301);
      await expectLater(
        client.downloadRelease(tag),
        throwsA(isA<DisallowedRedirectException>()),
      );
      expect(github.requests, hasLength(2));
    });

    test('refuses a redirect without a location', () async {
      github.routes['$releases/download/$tag/substances.json'] = () async =>
          http.StreamedResponse(const Stream.empty(), 307);
      await expectLater(
        client.downloadRelease(tag),
        throwsA(isA<DisallowedRedirectException>()),
      );
    });

    test('refuses an oversize download by its declared length', () async {
      github.serve(
        '$releases/download/$tag/substances.json',
        List.filled(101, 0),
      );
      await expectLater(
        client.downloadRelease(tag),
        throwsA(isA<DownloadTooLargeException>()),
      );
    });

    test('refuses an oversize download that does not declare it', () async {
      github.routes['$releases/download/$tag/substances.json'] = () async =>
          http.StreamedResponse(
            Stream.fromIterable([List.filled(60, 0), List.filled(60, 0)]),
            200,
          );
      await expectLater(
        client.downloadRelease(tag),
        throwsA(isA<DownloadTooLargeException>()),
      );
    });

    test('caps the signature far below the dataset', () async {
      github
        ..serve('$releases/download/$tag/substances.json', [1])
        ..serve(
          '$releases/download/$tag/substances.json.sig',
          List.filled(1025, 0x41),
          declareLength: false,
        );
      await expectLater(
        DatasetDownloadClient(github.client).downloadRelease(tag),
        throwsA(isA<DownloadTooLargeException>()),
      );
    });

    test('refuses an error status', () async {
      await expectLater(
        client.downloadRelease(tag),
        throwsA(
          isA<DownloadStatusException>().having(
            (e) => '$e',
            'text',
            contains('404'),
          ),
        ),
      );
    });

    test('times out a server that does not answer', () async {
      github.routes['$releases/download/$tag/substances.json'] = () =>
          Completer<http.StreamedResponse>().future;
      await expectLater(
        client.downloadRelease(tag),
        throwsA(isA<DownloadTimeoutException>()),
      );
    });

    test('times out a body that never ends', () async {
      final body = StreamController<List<int>>();
      addTearDown(body.close);
      github.routes['$releases/download/$tag/substances.json'] = () async =>
          http.StreamedResponse(body.stream, 200);
      await expectLater(
        client.downloadRelease(tag),
        throwsA(isA<DownloadTimeoutException>()),
      );
    });

    test('one timeout covers the request, the redirect and the body', () async {
      // Each step alone fits in the 200 ms timeout; together they do not.
      github.routes['$releases/download/$tag/substances.json'] = () async {
        await Future<void>.delayed(const Duration(milliseconds: 120));
        return http.StreamedResponse(
          const Stream.empty(),
          302,
          headers: {'location': '$assets/s'},
        );
      };
      github.routes['$assets/s'] = () async => http.StreamedResponse(
        Stream.fromFuture(
          Future.delayed(const Duration(milliseconds: 120), () => [1]),
        ),
        200,
      );
      await expectLater(
        client.downloadRelease(tag),
        throwsA(isA<DownloadTimeoutException>()),
      );
    });

    test('never reads the body of a redirect or an error', () async {
      var cancelled = 0;
      Stream<List<int>> endless() {
        late final StreamController<List<int>> body;
        return (body = StreamController<List<int>>(
          onListen: () => body.add(List.filled(10, 0)),
          onCancel: () => cancelled++,
        )).stream;
      }

      github.routes['$releases/download/$tag/substances.json'] = () async =>
          http.StreamedResponse(
            endless(),
            302,
            headers: {'location': '$assets/s'},
          );
      github.routes['$assets/s'] = () async =>
          http.StreamedResponse(endless(), 500);
      await expectLater(
        client.downloadRelease(tag),
        throwsA(isA<DownloadStatusException>()),
      );
      expect(cancelled, 2);
    });

    for (final error in [
      const SocketException('connection refused'),
      const HandshakeException('bad certificate'),
      const TlsException('TLS failure'),
    ]) {
      test('reports ${error.runtimeType} as a failed connection', () async {
        final failing = DatasetDownloadClient(MockClient((_) => throw error));
        await expectLater(
          failing.downloadRelease(tag),
          throwsA(isA<DownloadNetworkException>()),
        );
        await expectLater(
          failing.resolveLatestTag(),
          throwsA(isA<DownloadNetworkException>()),
        );
      });
    }

    test('reports a failed connection', () async {
      final failing = DatasetDownloadClient(
        MockClient((_) => throw http.ClientException('no network')),
      );
      await expectLater(
        failing.downloadRelease(tag),
        throwsA(isA<DownloadNetworkException>()),
      );
    });

    test('reports a body that fails', () async {
      github.routes['$releases/download/$tag/substances.json'] = () async =>
          http.StreamedResponse(
            Stream<List<int>>.error(const FormatException('reset')),
            200,
          );
      await expectLater(
        client.downloadRelease(tag),
        throwsA(isA<DownloadNetworkException>()),
      );
    });

    test(
      'refuses a tag that is not a dataset tag, before any request',
      () async {
        for (final bad in [
          'v1.0.0',
          'dataset-v1.0',
          'dataset-v01.0.0',
          '../x',
        ]) {
          await expectLater(
            client.downloadRelease(bad),
            throwsA(isA<ReleaseTagException>()),
          );
        }
        expect(github.requests, isEmpty);
      },
    );
  });

  group('resolveLatestTag', () {
    test('reads the tag from the redirect, without following it', () async {
      github.redirect('$releases/latest', '$releases/tag/$tag');
      expect(await client.resolveLatestTag(), tag);
      expect(github.requests.single.url.path, '/Zadrya/Data/releases/latest');
    });

    test('accepts a relative location', () async {
      github.redirect('$releases/latest', '/Zadrya/Data/releases/tag/$tag');
      expect(await client.resolveLatestTag(), tag);
    });

    for (final location in [
      'https://github.com/Other/Repo/releases/tag/$tag',
      '$releases/tag/v1.0.0',
      'https://evil.example/Zadrya/Data/releases/tag/$tag',
    ]) {
      test('refuses a redirect to $location', () async {
        github.redirect('$releases/latest', location);
        await expectLater(
          client.resolveLatestTag(),
          throwsA(isA<ReleaseTagException>()),
        );
      });
    }

    test('refuses an answer without a redirect', () async {
      github.serve('$releases/latest', [1]);
      await expectLater(
        client.resolveLatestTag(),
        throwsA(isA<ReleaseTagException>()),
      );
    });
  });

  group('downloadManifest and downloadDataset', () {
    test('the manifest alone, then the signed files', () async {
      serveRelease();
      final manifest = await client.downloadManifest(tag);
      expect(utf8.decode(manifest), '{"manifest": 1}');
      expect(github.requests.map((r) => r.url.path.split('/').last), [
        'manifest.json',
        'manifest.json',
      ]);
      final files = await client.downloadDataset(tag, manifest: manifest);
      expect(utf8.decode(files.substances), '{"dataset": 1}');
      expect(utf8.decode(files.signature), 'signature\n');
      expect(files.manifest, same(manifest));
      expect(github.requests, hasLength(6));
    });

    test('caps the manifest far below the dataset', () async {
      github.serve(
        '$releases/download/$tag/manifest.json',
        List.filled(64 * 1024 + 1, 0x20),
        declareLength: false,
      );
      await expectLater(
        DatasetDownloadClient(github.client).downloadManifest(tag),
        throwsA(isA<DownloadTooLargeException>()),
      );
    });

    test('the default caps: the dataset under the 40 MB of the spec', () {
      final defaults = DatasetDownloadClient(github.client);
      expect(defaults.maxDatasetBytes, lessThan(40 * 1000 * 1000));
      expect(defaults.maxManifestBytes, 64 * 1024);
      expect(defaults.maxSignatureBytes, 1024);
    });

    test('refuses a tag that is not a dataset tag, before any request', () {
      expect(
        () => client.downloadManifest('v1'),
        throwsA(isA<ReleaseTagException>()),
      );
      expect(
        () => client.downloadDataset('v1', manifest: Uint8List(0)),
        throwsA(isA<ReleaseTagException>()),
      );
      expect(github.requests, isEmpty);
    });
  });

  group('requests', () {
    test('carry no header, no query and no body of the app', () async {
      serveRelease();
      github.redirect('$releases/latest', '$releases/tag/$tag');
      await client.resolveLatestTag();
      await client.downloadRelease(tag);
      expect(github.requests, hasLength(7));
      for (final request in github.requests) {
        expect(request.method, 'GET');
        expect(request.headers, isEmpty);
        expect(request.url.hasQuery, isFalse);
        expect(request.url.hasFragment, isFalse);
        expect(request.contentLength, anyOf(isNull, 0));
        expect(request.persistentConnection, isFalse);
      }
    });
  });

  group('cancellation', () {
    test('before the first request sends nothing', () async {
      serveRelease();
      final cancellation = DownloadCancellation()..cancel();
      await expectLater(
        client.downloadManifest(tag, cancellation: cancellation),
        throwsA(isA<DownloadCancelledException>()),
      );
      await expectLater(
        client.resolveLatestTag(cancellation: cancellation),
        throwsA(isA<DownloadCancelledException>()),
      );
      expect(github.requests, isEmpty);
    });

    test('stops a request that waits for an answer', () async {
      final answered = Completer<http.StreamedResponse>();
      github.routes['$releases/download/$tag/manifest.json'] = () =>
          answered.future;
      final cancellation = DownloadCancellation();
      final download = client.downloadManifest(tag, cancellation: cancellation);
      await pumpEventQueue();
      cancellation.cancel();
      await expectLater(download, throwsA(isA<DownloadCancelledException>()));
      // The request was abortable, and an answer that comes late is never
      // read.
      expect(github.requests.single, isA<http.Abortable>());
      var listened = false;
      answered.complete(
        http.StreamedResponse(
          Stream.fromIterable([
            [1],
          ]).map((chunk) {
            listened = true;
            return chunk;
          }),
          200,
        ),
      );
      await pumpEventQueue();
      expect(listened, isFalse);
    });

    test('stops a body that is still arriving', () async {
      final body = StreamController<List<int>>();
      var cancelled = false;
      body.onCancel = () => cancelled = true;
      github.routes['$releases/download/$tag/manifest.json'] = () async =>
          http.StreamedResponse(body.stream, 200);
      final cancellation = DownloadCancellation();
      final download = client.downloadManifest(tag, cancellation: cancellation);
      await pumpEventQueue();
      body.add([1, 2]);
      cancellation.cancel();
      await expectLater(download, throwsA(isA<DownloadCancelledException>()));
      expect(cancelled, isTrue);
      await body.close();
    });

    test('a body error after a cancellation is a cancellation', () async {
      final cancellation = DownloadCancellation();
      final body = StreamController<List<int>>();
      github.routes['$releases/download/$tag/manifest.json'] = () async =>
          http.StreamedResponse(body.stream, 200);
      final download = client.downloadManifest(tag, cancellation: cancellation);
      await pumpEventQueue();
      cancellation.cancel();
      body.addError(http.RequestAbortedException());
      await expectLater(download, throwsA(isA<DownloadCancelledException>()));
      await body.close();
    });

    test('an aborted request is a cancellation', () async {
      final cancellation = DownloadCancellation();
      final aborting = DatasetDownloadClient(
        MockClient((request) async {
          cancellation.cancel();
          throw http.RequestAbortedException(request.url);
        }),
      );
      await expectLater(
        aborting.downloadManifest(tag, cancellation: cancellation),
        throwsA(isA<DownloadCancelledException>()),
      );
    });

    test('cancel twice does nothing more', () {
      final cancellation = DownloadCancellation()
        ..cancel()
        ..cancel();
      expect(cancellation.isCancelled, isTrue);
    });
  });

  test('close closes the HTTP client', () async {
    var closed = false;
    final spy = _ClosingClient(() => closed = true);
    DatasetDownloadClient(spy).close();
    expect(closed, isTrue);
  });

  test('versionOfTag reads the version of a dataset tag', () {
    expect(DatasetDownloadClient.versionOfTag('dataset-v1.20.3'), '1.20.3');
    expect(
      const DownloadTimeoutException('x').toString(),
      'DatasetDownloadException: x',
    );
  });
}

final class _ClosingClient extends http.BaseClient {
  new(this.onClose);

  final void Function() onClose;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) =>
      throw UnimplementedError();

  @override
  void close() => onClose();
}
