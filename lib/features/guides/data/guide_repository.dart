// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/services.dart';
import 'package:zadrya/features/guides/domain/guide_catalog.dart';

/// The languages the guides are written in, each with its own asset
/// (docs/adr/0028-guides.md). The first one is the fallback.
const guideLanguages = ['en', 'es'];

/// The asset of the guides in [language], one of [guideLanguages].
String guideAsset(String language) => 'assets/guides/guides_$language.json';

/// Reads the bundled guides. They ship with the app, so they are always
/// available offline, and nothing is ever downloaded.
class GuideRepository {
  /// Creates the repository over the app's asset bundle.
  const new(this._bundle);

  final AssetBundle _bundle;

  /// The language of the guides shown for the app language [languageCode]:
  /// that language when the guides are written in it, English otherwise.
  static String languageFor(String languageCode) =>
      guideLanguages.contains(languageCode) ? languageCode : guideLanguages[0];

  /// The catalog for the app language [languageCode].
  ///
  /// Throws a [GuideFormatException] when the asset is not a valid catalog
  /// or is written in another language than its name says: the screen then
  /// shows an error, never part of a catalog.
  Future<GuideCatalog> load(String languageCode) async {
    final language = languageFor(languageCode);
    final catalog = parseGuideCatalog(
      await _bundle.loadString(guideAsset(language), cache: false),
    );
    if (catalog.language != language) {
      throw GuideFormatException(
        '${guideAsset(language)} is written in "${catalog.language}"',
      );
    }
    return catalog;
  }
}
