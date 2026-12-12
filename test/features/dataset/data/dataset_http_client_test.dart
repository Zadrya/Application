// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/features/dataset/data/dataset_http_client.dart';

/// The files of `lib/` that may name an HTTP client: the factory and the
/// download client that uses it (docs/adr/0046-dataset-update-flow.md).
const httpFiles = {
  'lib/features/dataset/data/dataset_http_client.dart',
  'lib/features/dataset/data/dataset_download_client.dart',
};

void main() {
  test('the client sends a fixed User-Agent and no cookie', () async {
    // A loopback server stands in for GitHub: the request shows exactly
    // what the client adds. The download client never sends here, as it
    // refuses every host but GitHub's.
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(server.close);
    final received = <HttpHeaders>[];
    server.listen((request) async {
      received.add(request.headers);
      request.response
        ..statusCode = 200
        ..headers.add('set-cookie', 'session=1');
      await request.response.close();
    });
    // flutter_test answers every HttpClient with an error; this test needs
    // the real dart:io client the app builds.
    await HttpOverrides.runWithHttpOverrides(() async {
      final client = createDatasetHttpClient();
      addTearDown(client.close);
      final url = Uri.parse('http://127.0.0.1:${server.port}/x');
      await client.get(url);
      await client.get(url);
    }, _RealHttp());

    expect(received, hasLength(2));
    for (final headers in received) {
      expect(headers.value(HttpHeaders.userAgentHeader), datasetUserAgent);
      // A cookie the server set is never sent back.
      expect(headers[HttpHeaders.cookieHeader], isNull);
      final names = <String>[];
      headers.forEach((name, _) => names.add(name));
      expect(
        names.toSet().difference({'user-agent', 'accept-encoding', 'host'}),
        isEmpty,
        reason: 'only the headers dart:io always sends',
      );
    }
  });

  test('the User-Agent names no version and no device', () {
    expect(datasetUserAgent, 'Zadrya');
  });

  test('no other file of the app can build an HTTP client', () {
    final offenders = <String>[];
    final client = RegExp(
      r'''package:http/|\bHttpClient\s*\(|\bdart:html\b|package:web_socket|WebSocket\.connect|\bSocket\.connect|\bRawSocket\b|\bHttpClientRequest\b''',
    );
    for (final file in Directory('lib').listSync(recursive: true)) {
      if (file is! File || !file.path.endsWith('.dart')) continue;
      final path = file.path.replaceAll(r'\', '/');
      if (httpFiles.contains(path)) continue;
      if (client.hasMatch(file.readAsStringSync())) offenders.add(path);
    }
    expect(offenders, isEmpty);
  });
}

final class _RealHttp extends HttpOverrides;
