// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';

/// The icons themselves come from `tool/render-icons.py`, and `make
/// icons-check` compares them with their sources. These tests check that both
/// systems find them, and that they are what each system asks for.
void main() {
  const iconSet = 'ios/Runner/Assets.xcassets/AppIcon.appiconset';
  const res = 'android/app/src/main/res';

  /// The width, height and color type in the header of a PNG.
  (int, int, int) header(File png) {
    final bytes = png.readAsBytesSync().buffer.asByteData();
    expect(bytes.getUint32(0), 0x89504E47, reason: png.path);
    return (bytes.getUint32(16), bytes.getUint32(20), bytes.getUint8(25));
  }

  group('iOS', () {
    final contents = jsonDecode(
      File('$iconSet/Contents.json').readAsStringSync(),
    ) as Map<String, Object?>;
    final images = (contents['images']! as List).cast<Map<String, Object?>>();

    String look(Map<String, Object?> image) {
      final appearances = image['appearances'] as List?;
      if (appearances == null) return 'default';
      return (appearances.single as Map)['value'] as String;
    }

    test('the catalog names one icon for each look, and nothing else', () {
      expect(
        {for (final image in images) look(image): image['filename']},
        {
          'default': 'AppIcon.png',
          'dark': 'AppIcon-dark.png',
          'tinted': 'AppIcon-tinted.png',
        },
      );
      expect(images, hasLength(3));
      for (final image in images) {
        expect(image['idiom'], 'universal');
        expect(image['platform'], 'ios');
        expect(image['size'], '1024x1024');
      }
      expect(
        {
          for (final file in Directory(iconSet).listSync())
            file.uri.pathSegments.last,
        },
        {'Contents.json', for (final image in images) image['filename']},
      );
    });

    test('each icon has its size and its kind of color', () {
      // RGB without alpha, RGB with alpha, and gray without alpha.
      const colorTypes = {'default': 2, 'dark': 6, 'tinted': 0};
      for (final image in images) {
        expect(header(File('$iconSet/${image['filename']}')), (
          1024,
          1024,
          colorTypes[look(image)],
        ), reason: look(image));
      }
    });

    test('every configuration of the app uses that catalog', () {
      final project = File('ios/Runner.xcodeproj/project.pbxproj')
          .readAsStringSync();
      final names = RegExp('ASSETCATALOG_COMPILER_APPICON_NAME = (.*);')
          .allMatches(project)
          .map((match) => match[1]);
      expect(names, hasLength(3));
      expect(names.toSet(), {'AppIcon'});
    });
  });

  group('Android', () {
    String drawable(String layer) =>
        File('$res/drawable/ic_launcher_$layer.xml').readAsStringSync();

    test('the manifest names the adaptive icon, which has three layers', () {
      final manifest = File('android/app/src/main/AndroidManifest.xml')
          .readAsStringSync();
      expect(manifest, contains('android:icon="@mipmap/ic_launcher"'));
      expect(manifest, isNot(contains('android:roundIcon')));
      final icon = File('$res/mipmap-anydpi/ic_launcher.xml')
          .readAsStringSync();
      for (final layer in ['background', 'foreground', 'monochrome']) {
        expect(
          icon,
          contains('<$layer android:drawable="@drawable/ic_launcher_$layer"'),
        );
        expect(drawable(layer), contains('android:width="108dp"'));
        expect(drawable(layer), contains('android:height="108dp"'));
      }
    });

    test('no other file can take the place of a layer, as in dark mode', () {
      expect(
        {
          for (final file in Directory(res).listSync(recursive: true))
            if (file.uri.pathSegments.last.startsWith('ic_launcher_'))
              file.path.replaceAll(r'\', '/'),
        },
        {
          for (final layer in ['background', 'foreground', 'monochrome'])
            '$res/drawable/ic_launcher_$layer.xml',
        },
      );
    });

    test('no other file can take its place at some density', () {
      expect(
        [
          for (final file in Directory(res).listSync(recursive: true))
            if (file is File && file.path.contains('mipmap'))
              file.path.replaceAll(r'\', '/'),
        ],
        ['$res/mipmap-anydpi/ic_launcher.xml'],
      );
    });

    test('the sun stays inside the safe zone', () {
      for (final layer in ['foreground', 'monochrome']) {
        final xml = drawable(layer);
        double number(String name) => double.parse(
          RegExp('android:$name="([0-9.]+)"').firstMatch(xml)![1]!,
        );
        final perDp = number('viewportWidth') / 108;
        final sun = RegExp('android:pathData="([^"]*)"').firstMatch(xml)![1]!;
        final numbers = [
          for (final match in RegExp('-?[0-9.]+').allMatches(sun))
            double.parse(match[0]!),
        ];
        // The control points too: a curve never leaves the area they span.
        for (var i = 0; i < numbers.length; i += 2) {
          final x = (numbers[i] + number('translateX')) / perDp - 54;
          final y = (numbers[i + 1] + number('translateY')) / perDp - 54;
          expect(sqrt(x * x + y * y), lessThan(33), reason: '$layer: $x, $y');
        }
      }
    });
  });
}
