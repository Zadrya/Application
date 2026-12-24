// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/core/platform/app_icon.dart';

/// The icons themselves come from `tool/render-icons.py`, and `make
/// icons-check` compares them with their sources. These tests check that both
/// systems find them, and that they are what each system asks for.
void main() {
  const catalog = 'ios/Runner/Assets.xcassets';
  const res = 'android/app/src/main/res';

  /// The width, height and color type in the header of a PNG.
  (int, int, int) header(File png) {
    final bytes = png.readAsBytesSync().buffer.asByteData();
    expect(bytes.getUint32(0), 0x89504E47, reason: png.path);
    return (bytes.getUint32(16), bytes.getUint32(20), bytes.getUint8(25));
  }

  /// The icon set of [icon], as `AppIconSwitcher.swift` names it.
  String iosName(AppIcon icon) =>
      icon == AppIcon.main ? 'AppIcon' : 'AppIcon-${icon.name}';

  for (final icon in AppIcon.values) {
    final name = iosName(icon);
    final iconSet = '$catalog/$name.appiconset';
    group('iOS, ${icon.name}', () {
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
            'default': '$name.png',
            'dark': '$name-dark.png',
            'tinted': '$name-tinted.png',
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
        // RGB without alpha, RGB with alpha (only the main one lets the
        // system's dark background through), and gray without alpha.
        final colorTypes = {
          'default': 2,
          'dark': icon == AppIcon.main ? 6 : 2,
          'tinted': 0,
        };
        for (final image in images) {
          expect(header(File('$iconSet/${image['filename']}')), (
            1024,
            1024,
            colorTypes[look(image)],
          ), reason: look(image));
        }
      });
    });
  }

  group('iOS', () {
    test('every configuration of the app uses that catalog', () {
      final project = File('ios/Runner.xcodeproj/project.pbxproj')
          .readAsStringSync();
      final names = RegExp('ASSETCATALOG_COMPILER_APPICON_NAME = (.*);')
          .allMatches(project)
          .map((match) => match[1]);
      expect(names, hasLength(3));
      expect(names.toSet(), {'AppIcon'});
    });

    test('every configuration of the app includes the other icons, and the '
        'catalog holds no more', () {
      final project = File('ios/Runner.xcodeproj/project.pbxproj')
          .readAsStringSync();
      final lists = RegExp(
        'ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES = "(.*)";',
      ).allMatches(project).map((match) => match[1]!);
      final others = AppIcon.values.skip(1).map(iosName).toSet();
      expect(lists, hasLength(3));
      for (final list in lists) {
        expect(list.split(' ').toSet(), others);
      }
      expect(
        {
          for (final entry in Directory(catalog).listSync())
            if (entry.path.endsWith('.appiconset'))
              entry.uri.pathSegments.lastWhere((s) => s.isNotEmpty),
        },
        {for (final icon in AppIcon.values) '${iosName(icon)}.appiconset'},
      );
    });

    test('the native code knows the icons of the app', () {
      expect(
        File('ios/Runner/AppIconSwitcher.swift').readAsStringSync(),
        contains('case ${AppIcon.values.map((i) => i.name).join(', ')}\n'),
      );
    });
  });

  group('Android', () {
    String drawable(String layer) =>
        File('$res/drawable/ic_launcher_$layer.xml').readAsStringSync();

    final manifest = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync();

    /// The background and the foreground of [icon]: the themed picture is the
    /// same for all, since the system gives it its colors.
    String prefix(AppIcon icon) => icon == AppIcon.main ? '' : '${icon.name}_';

    test('each icon is a launcher entry of its own, with the main one alone '
        'enabled', () {
      final aliases = {
        for (final match in RegExp(
          '<activity-alias(.*?)</activity-alias>',
          dotAll: true,
        ).allMatches(manifest))
          RegExp('android:name="([^"]*)"').firstMatch(match[1]!)![1]!:
              match[1]!,
      };
      // For ever: a user who chose one that an update removes would have no
      // launcher entry until the app repairs it.
      expect(aliases.keys, [
        '.IconMain',
        '.IconLight',
        '.IconBlue',
        '.IconGold',
      ]);
      final native = File(
        'android/app/src/main/kotlin/io/github/zadrya/app/AppIcons.kt',
      ).readAsStringSync();
      for (final (index, icon) in AppIcon.values.indexed) {
        final MapEntry(key: name, value: alias) = aliases.entries.elementAt(
          index,
        );
        expect(
          native,
          contains(
            '${icon.name.toUpperCase()}("${icon.name}", '
            '"io.github.zadrya.app$name")',
          ),
        );
        final file =
            'ic_launcher${icon == AppIcon.main ? '' : '_${icon.name}'}';
        expect(alias, contains('android:icon="@mipmap/$file"'));
        expect(alias, contains('android:enabled="${icon == AppIcon.main}"'));
        expect(alias, contains('android:targetActivity=".MainActivity"'));
        expect(alias, contains('android.intent.category.LAUNCHER'));
      }
    });

    test('the activity itself has no entry, but can be found to open', () {
      final activity = RegExp(
        r'<activity\s(.*?)</activity>',
        dotAll: true,
      ).firstMatch(manifest)![1]!;
      expect(activity, contains('android:name=".MainActivity"'));
      expect(activity, isNot(contains('android.intent.category.LAUNCHER"')));
      expect(activity, contains('android.intent.category.INFO"'));
    });

    test('the manifest names the adaptive icon, which has three layers', () {
      expect(manifest, contains('android:icon="@mipmap/ic_launcher"'));
      expect(manifest, isNot(contains('android:roundIcon')));
      for (final icon in AppIcon.values) {
        final file = icon == AppIcon.main ? '' : '_${icon.name}';
        final xml = File('$res/mipmap-anydpi/ic_launcher$file.xml')
            .readAsStringSync();
        for (final (layer, name) in [
          ('background', '${prefix(icon)}background'),
          ('foreground', '${prefix(icon)}foreground'),
          ('monochrome', 'monochrome'),
        ]) {
          expect(
            xml,
            contains('<$layer android:drawable="@drawable/ic_launcher_$name"'),
          );
          expect(drawable(name), contains('android:width="108dp"'));
          expect(drawable(name), contains('android:height="108dp"'));
        }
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
          '$res/drawable/ic_launcher_monochrome.xml',
          for (final icon in AppIcon.values)
            for (final layer in ['background', 'foreground'])
              '$res/drawable/ic_launcher_${prefix(icon)}$layer.xml',
          for (final icon in AppIcon.values.skip(1))
            '$res/mipmap-anydpi/ic_launcher_${icon.name}.xml',
        },
      );
    });

    test('no other file can take its place at some density', () {
      expect(
        {
          for (final file in Directory(res).listSync(recursive: true))
            if (file is File && file.path.contains('mipmap'))
              file.path.replaceAll(r'\', '/'),
        },
        {
          '$res/mipmap-anydpi/ic_launcher.xml',
          for (final icon in AppIcon.values.skip(1))
            '$res/mipmap-anydpi/ic_launcher_${icon.name}.xml',
        },
      );
    });

    test('the sun stays inside the safe zone', () {
      for (final layer in [
        'monochrome',
        for (final icon in AppIcon.values) '${prefix(icon)}foreground',
      ]) {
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

  test('each icon has a picture for the screens', () {
    for (final icon in AppIcon.values) {
      expect(header(File(icon.picture)), (168, 168, 2), reason: icon.name);
    }
  });
}
