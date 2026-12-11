// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:url_launcher/url_launcher.dart';

part 'external_link.g.dart';

/// Opens [uri] outside the app; true when the system opened it.
typedef ExternalLinkOpener = Future<bool> Function(Uri uri);

/// Opens an address in the external browser, never in an in-app web view
/// (docs/adr/0025-catalog-search-and-substance-screens.md). The browser makes
/// the connection; the app sends nothing. Widget tests override it.
@Riverpod(keepAlive: true)
ExternalLinkOpener externalLinkOpener(Ref ref) =>
    (uri) => launchUrl(uri, mode: LaunchMode.externalApplication);

/// The address of a PsychonautWiki article that the substance page may
/// open: [url] parsed, when it is `https` on `psychonautwiki.org` with no
/// user information and the default port; null otherwise, and the page then
/// offers no link. The dataset schema already requires such addresses; this
/// is the last check before the browser.
Uri? psychonautWikiArticle(String url) {
  final uri = Uri.tryParse(url);
  if (uri == null ||
      uri.scheme != 'https' ||
      uri.host != 'psychonautwiki.org' ||
      uri.userInfo.isNotEmpty ||
      uri.hasPort) {
    return null;
  }
  return uri;
}
