// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/core/app_version.dart';

void main() {
  test('appVersion is the version of pubspec.yaml, without the build', () {
    final line = File('pubspec.yaml')
        .readAsLinesSync()
        .singleWhere((l) => l.startsWith('version: '));
    expect(line.substring('version: '.length).split('+').first, appVersion);
  });
}
