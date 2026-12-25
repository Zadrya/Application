// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/core/theme/night_palette.dart';

/// The Android widget is drawn from XML resources, which cannot use the tokens
/// and texts of the app (docs/adr/0058-android-widget.md).
void main() {
  /// The names and values of the [type] resources in the XML [source].
  Map<String, String> resources(String type, String source) => {
    for (final match in RegExp(
      '<$type name="([^"]+)"[^>]*>([^<]*)</$type>',
    ).allMatches(source))
      match[1]!: match[2]!,
  };

  String hex(Color color) =>
      '#${(color.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}'
          .toUpperCase();

  test('the widget has the colors of the light and the dark palette', () {
    final light = File('android/app/src/main/res/values/widget.xml');
    final dark = File('android/app/src/main/res/values-night/widget.xml');

    // contrast_test.dart checks the pairs of texts.
    expect(resources('color', light.readAsStringSync()), {
      'widget_background': hex(NightPalette.dawn),
      'widget_text': hex(NightPalette.ink),
      'widget_secondary_text': hex(NightPalette.inkSecondary),
      'widget_curve': hex(NightPalette.ochre),
    });
    expect(resources('color', dark.readAsStringSync()), {
      'widget_background': hex(NightPalette.night),
      'widget_text': hex(NightPalette.text),
      'widget_secondary_text': hex(NightPalette.textSecondary),
      'widget_curve': hex(NightPalette.gold),
    });
  });

  // Android 16 and later offer a widget on the lock screen, where anyone can
  // read it, unless it refuses with not_keyguard.
  test('no widget is offered on the lock screen', () {
    final providers = {
      for (final entry in Directory(
        'android/app/src',
      ).listSync(recursive: true))
        if (entry is File && entry.path.endsWith('.xml'))
          if (entry.readAsStringSync() case final source
              when source.contains('<appwidget-provider'))
            entry.uri.pathSegments.last: [
              for (final match in RegExp(
                'android:widgetCategory="([^"]*)"',
              ).allMatches(source))
                match[1],
            ],
    };
    expect(providers, {
      'experience_widget.xml': ['home_screen|not_keyguard'],
    });
  });

  // The curve is drawn at full strength in this color, an estimate too.
  test('the curve reaches 3:1 on the widget', () {
    for (final (curve, background) in [
      (NightPalette.ochre, NightPalette.dawn),
      (NightPalette.gold, NightPalette.night),
    ]) {
      final [darker, lighter] = [
        curve.computeLuminance(),
        background.computeLuminance(),
      ]..sort();
      expect((lighter + 0.05) / (darker + 0.05), greaterThanOrEqualTo(3));
    }
  });

  test('every text is in English and in Spanish, with the same '
      'placeholders', () {
    final english = resources(
      'string',
      File('android/app/src/main/res/values/strings.xml').readAsStringSync(),
    );
    final spanish = resources(
      'string',
      File('android/app/src/main/res/values-es/strings.xml').readAsStringSync(),
    );

    expect(english, contains('widget_label'));
    expect(spanish.keys, unorderedEquals(english.keys));
    Set<String?> placeholders(String text) => {
      for (final match in RegExp(r'%\d\$s').allMatches(text)) match[0],
    };
    for (final MapEntry(:key, :value) in english.entries) {
      expect(placeholders(spanish[key]!), placeholders(value), reason: key);
    }
    expect(spanish.values.join(), isNot(contains('onsumo')));
  });

  group('the layouts', () {
    final layouts = {
      for (final file in Directory(
        'android/app/src/main/res/layout',
      ).listSync().cast<File>())
        file.uri.pathSegments.last.split('.').first: file.readAsStringSync(),
    };
    Set<String?> found(String pattern, String layout) => {
      for (final match in RegExp(pattern).allMatches(layouts[layout]!))
        match[1],
    };

    test('are those of the widget', () {
      expect(layouts.keys, {
        'widget_nothing',
        'widget_active_unnamed',
        'widget_active',
        'widget_active_wide',
        // The room for them in the live display (ADR 0064).
        'live_display',
      });
    });

    // A home screen shows an error in place of any other.
    test('have only views that a home screen draws', () {
      for (final name in layouts.keys) {
        expect(
          {'LinearLayout', 'TextView', 'ImageView', 'Chronometer'},
          containsAll(found(r'<(\w+)[\s>]', name)..remove('xml')),
          reason: name,
        );
      }
    });

    test('have no place for a name, a curve or an end while names are '
        'hidden', () {
      expect(found(r'@\+id/(\w+)', 'widget_active_unnamed'), {
        'widget_since',
        'widget_time',
        // Only what the time counts from: WidgetPlanTest.kt.
        'widget_spoken',
      });
    });

    test('have the height in the live display that is counted with', () {
      final room = File(
        'android/app/src/main/kotlin/io/github/zadrya/app/LiveDisplayRoom.kt',
      ).readAsStringSync();
      final height = RegExp(r'HEIGHT = (\d+)').firstMatch(room)![1]!;
      expect(found(r'layout_height="(\w+)"', 'live_display'), {'${height}dp'});
    });

    test('have the same parts beside the time as under it', () {
      final parts = found(r'@\+id/(\w+)', 'widget_active');
      expect(parts, hasLength(9));
      expect(found(r'@\+id/(\w+)', 'widget_active_wide'), parts);
    });

    test('have the sizes that WidgetPlan.kt counts with', () {
      final plan = File(
        'android/app/src/main/kotlin/io/github/zadrya/app/WidgetPlan.kt',
      ).readAsStringSync();
      double constant(String name) =>
          double.parse(RegExp('$name = ([0-9.]+)f').firstMatch(plan)![1]!);
      for (final name in ['widget_active', 'widget_active_wide']) {
        double size(String id) => double.parse(
          RegExp('@\\+id/$id"[^>]*android:textSize="([0-9]+)[sd]p"')
              .firstMatch(layouts[name]!)![1]!,
        );
        expect(size('widget_name'), constant('NAME_TEXT'));
        expect(size('widget_since'), constant('LABEL_TEXT'));
        expect(size('widget_time'), constant('TIME_TEXT'));
        for (final id in ['widget_note', 'widget_start', 'widget_end']) {
          expect(size(id), constant('NOTE_TEXT'), reason: id);
        }
        for (final (attribute, value) in [
          ('paddingHorizontal', 'PADDING_X'),
          ('paddingVertical', 'PADDING_Y'),
        ]) {
          expect(found('android:$attribute="([0-9]+)dp"', name), {
            constant(value).toInt().toString(),
          });
        }
      }
    });

    // Android scales sp again when the system text changes, without a drawing.
    test('leave the size of every text to the drawing', () {
      for (final name in layouts.keys.toSet()..remove('widget_nothing')) {
        expect(layouts[name], isNot(contains('sp"')), reason: name);
      }
      expect(layouts['widget_nothing'], contains('autoSizeTextType="uniform"'));
    });

    test('say nothing about safety or activity when there is nothing to '
        'draw', () {
      expect(found('android:text="([^"]+)"', 'widget_nothing'), {
        '@string/widget_nothing',
      });
      final provider = File(
        'android/app/src/main/res/xml/experience_widget.xml',
      ).readAsStringSync();
      for (final attribute in ['initialLayout', 'previewLayout']) {
        expect(provider, contains('$attribute="@layout/widget_nothing"'));
      }
    });
  });
}
