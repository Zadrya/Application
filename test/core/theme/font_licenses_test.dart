// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/core/theme/font_licenses.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('lists the Inter copyright notice and the OFL', () async {
    final entries = await fontLicenses(rootBundle).toList();

    expect(entries, hasLength(1));
    expect(entries.single.packages, ['Inter']);
    final text = entries.single.paragraphs.map((p) => p.text).join('\n');
    expect(text, contains('Copyright (c) 2016 The Inter Project Authors'));
    expect(text, contains('SIL OPEN FONT LICENSE Version 1.1'));
  });

  test('registers the font licenses with the LicenseRegistry', () async {
    registerFontLicenses(rootBundle);

    final packages = await LicenseRegistry.licenses
        .expand((entry) => entry.packages)
        .toList();
    expect(packages, contains('Inter'));
  });
}
