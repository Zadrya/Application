// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Widgets and the live display never show the color of a substance: with the
/// names hidden it would still tell the class
/// (docs/adr/0066-substance-colors.md, Outside the app).
void main() {
  final marks = RegExp(
    'substanceColor|substance_color|SubstanceDot|colorArgb|strokeOnLight',
    caseSensitive: false,
  );

  for (final (directory, extension) in [
    ('lib/features/surfaces', '.dart'),
    ('android/app/src/main', '.kt'),
    ('ios/Runner', '.swift'),
    ('ios/ZadryaWidgets', '.swift'),
  ]) {
    test('$directory does not know the colors of the substances', () {
      final files = [
        for (final file in Directory(directory).listSync(recursive: true))
          if (file is File && file.path.endsWith(extension)) file,
      ];
      expect(files, isNotEmpty);
      for (final file in files) {
        expect(
          marks.firstMatch(file.readAsStringSync())?.group(0),
          isNull,
          reason: file.path,
        );
      }
    });
  }
}
