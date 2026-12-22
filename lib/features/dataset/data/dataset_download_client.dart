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

/// The user cancelled the download.
final class DownloadCancelledException extends DatasetDownloadException {
  /// Creates the exception.
  const new(super.message);
}

/// A tag is not `dataset-vX.Y.Z`, or `latest` does not lead to one.
final class ReleaseTagException extends DatasetDownloadException {
  /// Creates the exception.
  const new(super.message);
}

/// Lets the user stop a download: [cancel] aborts the request in flight and
/// every later one with a [DownloadCancelledException].
final class DownloadCancellation {
  final _cancelled = Completer<void>();

  /// Whether [cancel] was called.
  bool get isCancelled => _cancelled.isCompleted;

  /// Completes when [cancel] is called.
  Future<void> get whenCancelled => _cancelled.future;

  /// Stops the download. Calling it again does nothing.
  void cancel() {
    if (!_cancelled.isCompleted) _cancelled.complete();
  }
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
///   cancelled;
/// - it sets no header of its own (no cookie, nothing about the device):
///   the HTTP client from `createDatasetHttpClient` adds only a fixed
///   User-Agent;
/// - no URL the app builds carries a query. The one redirect GitHub answers
///   a download with does: its location is signed by GitHub, with an expiry
///   and the file name, and is followed as given;
/// - a [DownloadCancellation] stops it at any point.
///
/// It decides nothing about the content: `verifyRelease` does. The update
/// check of UC-13 drives it (docs/adr/0046-dataset-update-flow.md).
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

  /// Closes the HTTP client; the client cannot be used after this.
  void close() => _client.close();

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
  Future<String> resolveLatestTag({DownloadCancellation? cancellation}) async {
    final uri = Uri.parse('$releasesUri/latest');
    final deadline = Stopwatch()..start();
    final response = await _send(uri, _checkStart, deadline, cancellation);
    await _discard(response);
    // GitHub is down, limits requests or has no such page: try again later.
    // Any other answer that is not the expected redirect is refused below.
    if (response.statusCode >= 400) {
      throw DownloadStatusException('$uri answered ${response.statusCode}');
    }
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
  Future<ReleaseFiles> downloadRelease(
    String tag, {
    DownloadCancellation? cancellation,
  }) async {
    final (substances, signature) = await _signedFiles(tag, cancellation);
    return ReleaseFiles(
      substances: substances,
      signature: signature,
      manifest: await downloadManifest(tag, cancellation: cancellation),
    );
  }

  /// Downloads only `manifest.json` of the release tagged [tag], so that a
  /// release this app cannot use is refused before its dataset is fetched.
  Future<Uint8List> downloadManifest(
    String tag, {
    DownloadCancellation? cancellation,
  }) async {
    versionOfTag(tag);
    return await _download(
      _asset(tag, 'manifest.json'),
      maxManifestBytes,
      cancellation,
    );
  }

  /// Downloads `substances.json` and its signature of the release tagged
  /// [tag], and returns them with [manifest], the bytes of its manifest.
  Future<ReleaseFiles> downloadDataset(
    String tag, {
    required Uint8List manifest,
    DownloadCancellation? cancellation,
  }) async {
    final (substances, signature) = await _signedFiles(tag, cancellation);
    return ReleaseFiles(
      substances: substances,
      signature: signature,
      manifest: manifest,
    );
  }

  Future<(Uint8List, Uint8List)> _signedFiles(
    String tag,
    DownloadCancellation? cancellation,
  ) async {
    versionOfTag(tag);
    final substances = await _download(
      _asset(tag, 'substances.json'),
      maxDatasetBytes,
      cancellation,
    );
    final signature = await _download(
      _asset(tag, 'substances.json.sig'),
      maxSignatureBytes,
      cancellation,
    );
    return (substances, signature);
  }

  static Uri _asset(String tag, String name) =>
      Uri.parse('$releasesUri/download/$tag/$name');

  /// One file: the request, at most one redirect and the whole body, all
  /// within one [timeout].
  Future<Uint8List> _download(
    Uri uri,
    int maxBytes,
    DownloadCancellation? cancellation,
  ) async {
    final deadline = Stopwatch()..start();
    var response = await _send(uri, _checkStart, deadline, cancellation);
    if (_isRedirect(response.statusCode)) {
      await _discard(response);
      final target = _location(uri, response);
      if (target == null) {
        throw DisallowedRedirectException('$uri redirected without a location');
      }
      response = await _send(target, _checkAssetHost, deadline, cancellation);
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
    return await _read(response, maxBytes, uri, deadline, cancellation);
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
    DownloadCancellation? cancellation,
  ) async {
    check(uri);
    _throwIfCancelled(cancellation, uri);
    final request =
        http.AbortableRequest(
            'GET',
            uri,
            abortTrigger: cancellation?.whenCancelled,
          )
          ..followRedirects = false
          ..persistentConnection = false;
    final sent = _client.send(request);
    try {
      return await Future.any([
        sent,
        if (cancellation != null)
          cancellation.whenCancelled.then<http.StreamedResponse>(
            (_) => throw DownloadCancelledException('$uri was cancelled'),
          ),
      ]).timeout(_remaining(deadline, uri));
    } on Object catch (error, stack) {
      // A response that arrives after a timeout or a cancellation is never
      // read.
      unawaited(sent.then(_discard, onError: (Object _) {}));
      if (cancellation?.isCancelled ?? false) {
        throw DownloadCancelledException('$uri was cancelled');
      }
      throw switch (error) {
        DatasetDownloadException() => error,
        TimeoutException() => DownloadTimeoutException(
          '$uri took longer than $timeout',
        ),
        http.ClientException(:final message) => DownloadNetworkException(
          '$uri failed: $message',
        ),
        // SocketException, TlsException and HandshakeException.
        IOException() => DownloadNetworkException('$uri failed: $error'),
        _ => Error.throwWithStackTrace(error, stack),
      };
    }
  }

  static void _throwIfCancelled(DownloadCancellation? cancellation, Uri uri) {
    if (cancellation?.isCancelled ?? false) {
      throw DownloadCancelledException('$uri was cancelled');
    }
  }

  Future<Uint8List> _read(
    http.StreamedResponse response,
    int maxBytes,
    Uri uri,
    Stopwatch deadline,
    DownloadCancellation? cancellation,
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
    void fail(DatasetDownloadException error) {
      if (done.isCompleted) return;
      unawaited(subscription.cancel());
      done.completeError(error);
    }

    subscription = response.stream.listen(
      (chunk) {
        bytes.add(chunk);
        if (bytes.length > maxBytes) {
          fail(
            DownloadTooLargeException(
              '$uri is over the cap of $maxBytes bytes',
            ),
          );
        }
      },
      onError: (Object error) => fail(
        cancellation?.isCancelled ?? false
            ? DownloadCancelledException('$uri was cancelled')
            : DownloadNetworkException('$uri failed: $error'),
      ),
      onDone: () {
        if (!done.isCompleted) done.complete(bytes.takeBytes());
      },
      cancelOnError: true,
    );
    unawaited(
      cancellation?.whenCancelled.then(
        (_) => fail(DownloadCancelledException('$uri was cancelled')),
      ),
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
