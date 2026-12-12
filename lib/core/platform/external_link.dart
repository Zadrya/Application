// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:url_launcher/url_launcher.dart';

part 'external_link.g.dart';

/// Opens [uri] outside the app; true when the system opened it.
typedef ExternalLinkOpener = Future<bool> Function(Uri uri);

/// Opens an address in the external browser, never in an in-app web view
/// (docs/adr/0025-catalog-search-and-substance-screens.md). The browser makes
/// the connection; the app sends nothing. The substance page and the guides
/// use it; widget tests override it.
@Riverpod(keepAlive: true)
ExternalLinkOpener externalLinkOpener(Ref ref) =>
    (uri) => launchUrl(uri, mode: LaunchMode.externalApplication);
