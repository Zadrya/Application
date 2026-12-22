// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';

/// The User-Agent of every request: the same text on every device and in
/// every version, so it tells GitHub nothing a request for a Zadrya/Data
/// release does not already say.
const datasetUserAgent = 'Zadrya';

/// The only HTTP client the app builds (docs/adr/0046-dataset-update-flow.md):
/// `DatasetDownloadClient` sends every request through it, to the hosts it
/// allows, and imports `package:http` only for the types of the client it is
/// given. Nothing else in `lib/` may import that package, and nothing but this
/// file may create a client
/// (`test/features/dataset/data/dataset_http_client_test.dart`).
///
/// It is created only when a check runs. dart:io keeps no cookies, so none
/// is ever sent; the User-Agent is [datasetUserAgent] instead of the
/// default, which names the Dart version.
http.Client createDatasetHttpClient() => IOClient(
  HttpClient()
    ..userAgent = datasetUserAgent
    ..connectionTimeout = const Duration(seconds: 20)
    ..idleTimeout = const Duration(seconds: 1),
);
