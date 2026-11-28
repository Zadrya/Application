// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:zadrya/features/dataset/domain/release_verifier.dart';

/// A download of a dataset release failed before verification. The active
/// dataset is never touched. Messages are English, for logs and tests.
sealed class DatasetDownloadException implements Exception {
  const new(this.message);

  /// What failed.
  final String message;

  @override
  String toString() => 'DatasetDownloadException: $message';
}

/// A request or a redirect named a host, a scheme or a port that the app
/// never contacts.
final class DisallowedHostException extends DatasetDownloadException {
  /// Creates the exception.
  const new(super.message);
}

/// The server redirected more than once, or without a usable location.
final class DisallowedRedirectException extends DatasetDownloadException {
  /// Creates the exception.
  const new(super.message);
}

/// The response is larger than the cap for that file.
final class DownloadTooLargeException extends DatasetDownloadException {
  /// Creates the exception.
  const new(super.message);
}

/// The download took longer than the timeout.
final class DownloadTimeoutException extends DatasetDownloadException {
  /// Creates the exception.
  const new(super.message);
}

/// The server answered with a status other than success.
final class DownloadStatusException extends DatasetDownloadException {
  /// Creates the exception.
  const new(super.message);
}

/// The connection failed (no network, TLS failure, reset).
final class DownloadNetworkException extends DatasetDownloadException {
  /// Creates the exception.
  const new(super.message);
}

/// A tag is not `dataset-vX.Y.Z`, or `latest` does not lead to one.
final class ReleaseTagException extends DatasetDownloadException {
  /// Creates the exception.
  const new(super.message);
}

/// Downloads the three assets of a dataset release of Zadrya/Data, the only
/// network connection of the app (docs/SPEC.md, "Non-functional
/// requirements": Privacy).
///
/// The rules mirror `release_download.py` of Zadrya/Data:
/// - requests go only to `https://github.com/Zadrya/Data/releases/...`;
/// - redirects are never followed automatically: a download may take one
///   redirect, only to `release-assets.githubusercontent.com` or
///   `objects.githubusercontent.com` over https on the default port;
/// - `latest` is resolved once, from where GitHub redirects the latest
///   release page, so the three assets come from the same release;
/// - every file has a size cap, checked against `Content-Length` and while
///   reading, and every file one timeout that covers its request, its
///   redirect and its whole body;
/// - bodies it does not need are never read: their subscription is
///   cancelled.
///
/// It decides nothing about the content: `verifyRelease` does. It is not
/// wired to any screen or timer yet, and the app does not declare the
/// INTERNET permission: both come with UC-13 (docs/adr/0011-dataset-loading.md).
final class DatasetDownloadClient {
  /// Creates the client over an HTTP client, which tests replace.
  new(
    this._client, {
    this.timeout = const Duration(seconds: 30),
    this.maxDatasetBytes = 16 * 1024 * 1024,
    this.maxManifestBytes = 64 * 1024,
    this.maxSignatureBytes = 1024,
  });

  final http.Client _client;

  /// Limit of each file: its request, its redirect and its whole body.
  final Duration timeout;

  /// Cap of `substances.json`.
  final int maxDatasetBytes;

  /// Cap of `manifest.json`.
  final int maxManifestBytes;

  /// Cap of `substances.json.sig`, which is 89 bytes.
  final int maxSignatureBytes;

  /// The only host requests start at.
  static const releaseHost = 'github.com';

  /// The hosts GitHub redirects a release download to; nothing else.
  static const assetHosts = {
    'release-assets.githubusercontent.com',
    'objects.githubusercontent.com',
  };

  /// The release pages of the dataset repository.
  static final releasesUri = Uri.https(releaseHost, '/Zadrya/Data/releases');

  static final _tag = RegExp(
    r'^dataset-v((?:0|[1-9][0-9]*)\.(?:0|[1-9][0-9]*)\.(?:0|[1-9][0-9]*))$',
  );

  /// The dataset version that a `dataset-vX.Y.Z` tag names.
  static String versionOfTag(String tag) {
    final match = _tag.firstMatch(tag);
    if (match == null) {
      throw ReleaseTagException(
        '"$tag" is not a dataset release tag: it must be '
        'dataset-vMAJOR.MINOR.PATCH',
      );
    }
    return match.group(1)!;
  }

  /// The tag the latest release of Zadrya/Data has, read from the redirect
  /// of the latest release page, which is not followed.
  Future<String> resolveLatestTag() async {
    final uri = Uri.parse('$releasesUri/latest');
    final deadline = Stopwatch()..start();
    final response = await _send(uri, _checkStart, deadline);
    await _discard(response);
    final location = _location(uri, response);
    final prefix = '$releasesUri/tag/';
    final text = location?.toString() ?? '';
    if (!text.startsWith(prefix)) {
      throw const ReleaseTagException(
        'the latest release of Zadrya/Data does not lead to a release tag',
      );
    }
    final tag = text.substring(prefix.length);
    versionOfTag(tag);
    return tag;
  }

  /// Downloads the three assets of the release tagged [tag], as their exact
  /// bytes.
  Future<ReleaseFiles> downloadRelease(String tag) async {
    versionOfTag(tag);
    Uri asset(String name) => Uri.parse('$releasesUri/download/$tag/$name');
    return ReleaseFiles(
      substances: await _download(asset('substances.json'), maxDatasetBytes),
      signature: await _download(
        asset('substances.json.sig'),
        maxSignatureBytes,
      ),
      manifest: await _download(asset('manifest.json'), maxManifestBytes),
    );
  }

  /// One file: the request, at most one redirect and the whole body, all
  /// within one [timeout].
  Future<Uint8List> _download(Uri uri, int maxBytes) async {
    final deadline = Stopwatch()..start();
    var response = await _send(uri, _checkStart, deadline);
    if (_isRedirect(response.statusCode)) {
      await _discard(response);
      final target = _location(uri, response);
      if (target == null) {
        throw DisallowedRedirectException('$uri redirected without a location');
      }
      response = await _send(target, _checkAssetHost, deadline);
      if (_isRedirect(response.statusCode)) {
        await _discard(response);
        throw DisallowedRedirectException(
          '$target redirected again: one redirect is allowed',
        );
      }
    }
    if (response.statusCode != 200) {
      await _discard(response);
      throw DownloadStatusException(
        '${response.request?.url ?? uri} answered ${response.statusCode}',
      );
    }
    return await _read(response, maxBytes, uri, deadline);
  }

  /// What is left of the [timeout] of a download started at [deadline].
  Duration _remaining(Stopwatch deadline, Uri uri) {
    final left = timeout - deadline.elapsed;
    if (left <= Duration.zero) {
      throw DownloadTimeoutException('$uri took longer than $timeout');
    }
    return left;
  }

  /// A body the client does not need is never read: the subscription is
  /// cancelled at once, so a server cannot keep the app reading.
  static Future<void> _discard(http.StreamedResponse response) =>
      response.stream.listen(null).cancel();

  Future<http.StreamedResponse> _send(
    Uri uri,
    void Function(Uri uri) check,
    Stopwatch deadline,
  ) async {
    check(uri);
    final request = http.Request('GET', uri)
      ..followRedirects = false
      ..persistentConnection = false;
    try {
      return await _client.send(request).timeout(_remaining(deadline, uri));
    } on TimeoutException {
      throw DownloadTimeoutException('$uri took longer than $timeout');
    } on http.ClientException catch (error) {
      throw DownloadNetworkException('$uri failed: ${error.message}');
    } on IOException catch (error) {
      // SocketException, TlsException and HandshakeException.
      throw DownloadNetworkException('$uri failed: $error');
    }
  }

  Future<Uint8List> _read(
    http.StreamedResponse response,
    int maxBytes,
    Uri uri,
    Stopwatch deadline,
  ) async {
    final declared = response.contentLength;
    if (declared != null && declared > maxBytes) {
      await _discard(response);
      throw DownloadTooLargeException(
        '$uri is $declared bytes, the cap is $maxBytes',
      );
    }
    final bytes = BytesBuilder(copy: false);
    final done = Completer<Uint8List>();
    late final StreamSubscription<List<int>> subscription;
    subscription = response.stream.listen(
      (chunk) {
        bytes.add(chunk);
        if (bytes.length > maxBytes && !done.isCompleted) {
          unawaited(subscription.cancel());
          done.completeError(
            DownloadTooLargeException(
              '$uri is over the cap of $maxBytes bytes',
            ),
          );
        }
      },
      onError: (Object error) {
        if (!done.isCompleted) {
          done.completeError(DownloadNetworkException('$uri failed: $error'));
        }
      },
      onDone: () {
        if (!done.isCompleted) done.complete(bytes.takeBytes());
      },
      cancelOnError: true,
    );
    try {
      return await done.future.timeout(_remaining(deadline, uri));
    } on TimeoutException {
      unawaited(subscription.cancel());
      throw DownloadTimeoutException('$uri took longer than $timeout');
    } on DownloadTimeoutException {
      unawaited(subscription.cancel());
      rethrow;
    }
  }

  static bool _isRedirect(int status) =>
      status == 301 ||
      status == 302 ||
      status == 303 ||
      status == 307 ||
      status == 308;

  static Uri? _location(Uri base, http.StreamedResponse response) {
    final location = response.headers['location'];
    if (location == null || location.isEmpty) return null;
    try {
      return base.resolve(location);
    } on FormatException {
      return null;
    }
  }

  static void _checkStart(Uri uri) => _checkHost(uri, {releaseHost});

  static void _checkAssetHost(Uri uri) => _checkHost(uri, assetHosts);

  static void _checkHost(Uri uri, Set<String> hosts) {
    if (uri.scheme != 'https' ||
        !hosts.contains(uri.host) ||
        uri.hasPort && uri.port != 443 ||
        uri.userInfo.isNotEmpty) {
      throw DisallowedHostException(
        'the app never contacts ${uri.scheme}://${uri.host}'
        '${uri.hasPort ? ':${uri.port}' : ''}',
      );
    }
  }
}
