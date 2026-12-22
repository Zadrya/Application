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

/// Every way Dart and Flutter code can open a connection or resolve a name:
/// the clients of dart:io and of `package:http`, sockets, and the image and
/// asset classes that download. A name counts in any form (a call, a
/// tear-off such as `HttpClient.new`, a type, a library prefix before it).
final networkUse = RegExp(
  [
    // dart:io.
    r'\bHttpClient(Request|Response)?\b',
    r'\bHttpServer\b',
    r'\b(Raw|Secure|RawSecure|RawDatagram)?Socket\b',
    r'\b(Raw|Secure|RawSecure)?ServerSocket\b',
    r'\bWebSocket(Transformer)?\b',
    r'\bstartConnect\b',
    r'\bInternetAddress\b',
    r'\bNetworkInterface\b',
    // Flutter's classes that download with an HttpClient of their own. The
    // bare member also covers a dot shorthand, such as `.network(url)`.
    r'\.\s*(network|assetNetwork|memoryNetwork)\b',
    r'\bNetworkImage\b',
    r'\bNetworkAssetBundle\b',
    // package:http: the import, its clients and its functions under the
    // usual prefix.
    'package:http/',
    r'\b(IO|Browser|Retry|Mock|Cronet|Cupertino)Client\b',
    r'\bhttp\s*\.\s*(Client|runWithClient)\b',
    r'\bhttp\s*\.\s*(get|head|post|put|patch|delete|read|readBytes)\b',
    // Other libraries with a network API, whatever they are used for.
    'package:(web|web_socket|web_socket_channel|dio)/',
    'dart:(html|js_interop)',
  ].join('|'),
);

/// The uses of the network in [source], outside its comments.
List<String> networkUses(String source) {
  final code = source
      .split('\n')
      .where((line) => !line.trimLeft().startsWith('//'))
      .join('\n');
  return [for (final match in networkUse.allMatches(code)) match[0]!];
}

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

  group('the guard', () {
    for (final snippet in [
      'final c = HttpClient();',
      'final make = HttpClient.new;',
      'final c = io.HttpClient(context: context);',
      'HttpClient? client;',
      "Image.network('https://example.org/a.png')",
      'final build = Image.network;',
      "Image a = .network('https://example.org/a.png');",
      "const NetworkImage('https://example.org/a.png')",
      'NetworkAssetBundle(uri)',
      'FadeInImage.assetNetwork(placeholder: a, image: b)',
      'FadeInImage.memoryNetwork(placeholder: a, image: b)',
      "WebSocket.connect('wss://example.org')",
      "Socket.connect('example.org', 443)",
      "SecureSocket.connect('example.org', 443)",
      "RawSocket.connect('example.org', 443)",
      "RawSecureSocket.connect('example.org', 443)",
      'RawDatagramSocket.bind(address, 0)',
      'ServerSocket.bind(address, 0)',
      'RawSecureServerSocket.bind(address, 0, context)',
      "Socket.startConnect('example.org', 443)",
      'final start = startConnect;',
      "InternetAddress.lookup('example.org')",
      "import 'package:http/http.dart' as web;",
      'http.get(uri)',
      'await http.read(uri)',
      'http.Client()',
      'IOClient()',
      'RetryClient(inner)',
    ]) {
      test('catches $snippet', () => expect(networkUses(snippet), isNotEmpty));
    }

    for (final snippet in [
      'final c = createDatasetHttpClient();',
      'on SocketException catch (error) {',
      'DownloadNetworkException() => offline,',
      '// HttpClient in a comment',
      '  /// Never Image.network, see the ADR.',
      "Image.asset('assets/a.png')",
      "const AssetImage('assets/a.png')",
      "final uri = Uri.https('github.com', '/Zadrya/Data');",
      'launchUrl(uri)',
      'final networkUpdates = settings.networkUpdates;',
    ]) {
      test('allows $snippet', () => expect(networkUses(snippet), isEmpty));
    }
  });

  test('no other file of the app can open a connection', () {
    final offenders = <String, List<String>>{};
    for (final file in Directory('lib').listSync(recursive: true)) {
      if (file is! File || !file.path.endsWith('.dart')) continue;
      final path = file.path.replaceAll(r'\', '/');
      if (httpFiles.contains(path)) continue;
      final uses = networkUses(file.readAsStringSync());
      if (uses.isNotEmpty) offenders[path] = uses;
    }
    expect(offenders, isEmpty);
  });

  test('the download client builds no client of its own', () {
    final uses = networkUses(
      File('lib/features/dataset/data/dataset_download_client.dart')
          .readAsStringSync(),
    );
    // The import and the type of the client it is given.
    expect(uses.toSet(), {'package:http/', 'http.Client'});
  });
}

final class _RealHttp extends HttpOverrides;
