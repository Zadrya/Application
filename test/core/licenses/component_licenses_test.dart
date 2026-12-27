// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/core/licenses/component_licenses.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<Map<String, String>> texts(TargetPlatform platform) async => {
    await for (final entry in componentLicenses(rootBundle, platform))
      for (final name in entry.packages)
        name: entry.paragraphs.map((p) => p.text).join('\n'),
  };

  test('Android lists every component with its license', () async {
    final all = await texts(TargetPlatform.android);
    for (final MapEntry(key: name, value: start) in {
      'SQLite3 Multiple Ciphers': 'Copyright (c) 2019-2026 Ulrich Telle',
      'Material Icons': 'Apache License',
      'AndroidX': 'Apache License',
      'JSR 305 annotations': 'Brian Goetz',
      'Java library parts (desugar_jdk_libs)':
          '"CLASSPATH" EXCEPTION TO THE GPL',
      'Protocol Buffers (in Tink)': 'Copyright 2008 Google Inc.',
    }.entries) {
      expect(all[name], contains(start), reason: name);
    }
    expect(all.keys, containsAll(androidComponents.values.expand((n) => n)));
  });

  test('iOS lists only what every platform has', () async {
    expect((await texts(TargetPlatform.iOS)).keys, {
      'SQLite3 Multiple Ciphers',
      'SQLite',
      'Material Icons',
    });
  });

  test('the parts of SQLite3 Multiple Ciphers keep their notices', () async {
    final text = (await texts(TargetPlatform.iOS))['SQLite3 Multiple Ciphers'];
    for (final author in ['Frank Denis', 'Olivier Gay', 'Daniel Dinu']) {
      expect(text, contains(author));
    }
  });

  test('every license file is used', () {
    expect(
      {for (final file in Directory('assets/licenses').listSync()) file.path},
      {...bundledComponents.keys, ...androidComponents.keys},
    );
  });

  // The library changes with the package, so read the notices again: this
  // number and the file name the version (docs/adr/0068).
  test('the SQLite notices are those of the sqlite3 package in use', () {
    expect(
      File('pubspec.lock').readAsStringSync(),
      matches(RegExp(r'\n  sqlite3:\n(    .*\n)*    version: "3\.9\.3"')),
    );
  });
}
