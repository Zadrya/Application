// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/features/dataset/data/dataset_http_client.dart';

/// The only files of `lib/` that may name the network, each with the names it
/// uses (docs/adr/0046-dataset-update-flow.md).
const allowedUses = {
  // Builds the client.
  'lib/features/dataset/data/dataset_http_client.dart': {
    'package:http/',
    'http.Client',
    'IOClient',
    'HttpClient',
    'createDatasetHttpClient',
  },
  // Sends with the client it is given, to the allowed hosts only.
  'lib/features/dataset/data/dataset_download_client.dart': {
    'package:http/',
    'http.Client',
  },
  // Puts the first in the second.
  'lib/features/dataset/application/dataset_update.dart': {
    'createDatasetHttpClient',
    'datasetDownloadClientFactory',
    'datasetDownloadClientFactoryProvider',
  },
  'lib/features/dataset/application/dataset_update.g.dart': {
    'datasetDownloadClientFactory',
    'datasetDownloadClientFactoryProvider',
  },
};

/// The known ways Dart and Flutter code opens a connection or resolves a
/// name: the clients of dart:io and of `package:http`, sockets, the image and
/// asset classes that download, and the app's own client. A name counts in
/// any form (a call, a tear-off such as `HttpClient.new`, a type, a library
/// prefix before it).
final networkUse = RegExp(
  [
    // The app's own client, which has no host allowlist (that is in
    // DatasetDownloadClient), and the provider that builds one with it.
    r'\bcreateDatasetHttpClient\b',
    r'\bdatasetDownloadClientFactory(Provider)?\b',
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
    'package:(cupertino_http|cronet_http)/',
    'dart:(html|js_interop)',
    // Ways out of Dart, to C functions and other programs, and the web views
    // of url_launcher.
    'dart:ffi',
    r'\bDynamicLibrary\b',
    r'\bProcess\b',
    r'\b(inAppWebView|inAppBrowserView)\b',
  ].join('|'),
);

/// The uses of the network in [source], outside the comments that start a
/// line. A source with a block comment or a multi-line literal keeps them all,
/// as code can follow a `//` there: a doubt gives a false alarm.
List<String> networkUses(String source) {
  final code =
      source.contains(
        RegExp(
          r'\/\*|"""'
          "|'''",
        ),
      )
      ? source
      : source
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
      'await createDatasetHttpClient().post(uri, body: body);',
      'final c = createDatasetHttpClient();',
      'final make = createDatasetHttpClient;',
      'ref.read(datasetDownloadClientFactoryProvider)()',
      'final c = datasetDownloadClientFactory(ref)();',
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
      'HttpServer.bind(address, 0)',
      'NetworkInterface.list()',
      "import 'package:web/web.dart';",
      "import 'dart:js_interop';",
      '/*\n// */ HttpClient();',
      "'''\n// \${HttpClient()}\n'''",
      "import 'package:cupertino_http/cupertino_http.dart';",
      "import 'package:cronet_http/cronet_http.dart';",
      "import 'dart:ffi';",
      "DynamicLibrary.open('libcurl.so')",
      "Process.run('curl', [address])",
      "Process.start('curl', [address])",
      'launchUrl(uri, mode: LaunchMode.inAppWebView)',
    ]) {
      test(
        'catches ${snippet.replaceAll('\n', ' | ')}',
        () => expect(networkUses(snippet), isNotEmpty),
      );
    }

    for (final snippet in [
      'on SocketException catch (error) {',
      'DownloadNetworkException() => offline,',
      '// HttpClient in a comment',
      '  /// Never Image.network, see the ADR.',
      "Image.asset('assets/a.png')",
      "const AssetImage('assets/a.png')",
      "final uri = Uri.https('github.com', '/Zadrya/Data');",
      'launchUrl(uri, mode: LaunchMode.externalApplication)',
      'final networkUpdates = settings.networkUpdates;',
    ]) {
      test('allows $snippet', () => expect(networkUses(snippet), isEmpty));
    }
  });

  test('only the allowed files of lib/ name the network, each only with its '
      'own names', () {
    final found = <String, Set<String>>{};
    for (final file in Directory('lib').listSync(recursive: true)) {
      if (file is! File || !file.path.endsWith('.dart')) continue;
      final path = file.path.replaceAll(r'\', '/');
      final uses = networkUses(file.readAsStringSync()).toSet();
      if (uses.isNotEmpty) found[path] = uses;
    }
    expect(found, allowedUses);
  });
}

final class _RealHttp extends HttpOverrides;
