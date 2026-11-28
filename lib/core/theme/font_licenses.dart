// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// The asset that holds Inter's copyright notice and the OFL text.
const interLicenseAsset = 'assets/fonts/inter/LICENSE.txt';

/// The license entries of the bundled fonts, read from [bundle].
///
/// The SIL Open Font License asks that the copyright notice and the license
/// travel with every copy of the font, so the app's license page lists them.
Stream<LicenseEntry> fontLicenses(AssetBundle bundle) async* {
  yield LicenseEntryWithLineBreaks(const [
    'Inter',
  ], await bundle.loadString(interLicenseAsset));
}

/// Adds [fontLicenses] to the [LicenseRegistry]. Call once, before `runApp`.
void registerFontLicenses([AssetBundle? bundle]) {
  LicenseRegistry.addLicense(() => fontLicenses(bundle ?? rootBundle));
}
