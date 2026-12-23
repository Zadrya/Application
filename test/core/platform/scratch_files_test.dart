// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/core/platform/scratch_files.dart';

void main() {
  test('the staging directory is inside the given one, and a wipe requires '
      'it to be gone', () {
    final staging = exportStagingDirectory(Directory('/tmp/app'));

    expect(staging.path, '/tmp/app/export-staging');
    expect(mayHoldJournalCopy(staging), isTrue);
  });

  test('the copies of the plugins are known by their exact name', () {
    for (final name in [
      'share_plus',
      'file_picker',
      'flutter_file_picker',
      'io.github.zadrya.app-Inbox',
    ]) {
      expect(mayHoldJournalCopy(Directory('/cache/$name')), isTrue);
    }
    expect(mayHoldJournalCopy(Directory('/cache/WebView')), isFalse);
    expect(mayHoldJournalCopy(File('/share_plus/other')), isFalse);
  });

  test('the inbox of the iOS document picker is named after the app', () {
    final app = RegExp(r'PRODUCT_BUNDLE_IDENTIFIER = ([\w.]+);')
        .allMatches(
          File('ios/Runner.xcodeproj/project.pbxproj').readAsStringSync(),
        )
        .map((match) => match[1]!)
        .where((id) => !id.endsWith('.RunnerTests'))
        .where((id) => !id.endsWith('.ZadryaWidgets'))
        .toSet();
    expect(pickerDirectoryNames, contains('${app.single}-Inbox'));
  });
}
