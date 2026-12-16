// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:zadrya/features/dataset/domain/release_verifier.dart';

/// The release pages of Zadrya/Data.
const releases = 'https://github.com/Zadrya/Data/releases';

/// Where the fake redirects the release files.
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
