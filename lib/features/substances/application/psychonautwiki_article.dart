// SPDX-License-Identifier: GPL-3.0-or-later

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
