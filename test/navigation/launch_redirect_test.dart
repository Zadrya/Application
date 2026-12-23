// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/features/onboarding/application/launch_controller.dart';
import 'package:zadrya/navigation/router.dart';

void main() {
  const failed = LaunchFailed(
    InitializationStep.key,
    KeyMissingForExistingDatabase(),
  );
  const paths = [
    '/journal',
    '/settings',
    '/setup',
    '/welcome',
    '/start',
    '/start/import',
  ];

  test('every state before ready keeps the user on its screen', () {
    for (final (state, screen) in [
      (const LaunchChecking(), '/setup'),
      (const LaunchInitializing(InitializationStep.database), '/setup'),
      (failed, '/setup'),
      (const LaunchWelcome(), '/welcome'),
      (const LaunchChoice(), '/start'),
    ]) {
      for (final path in paths) {
        final stays =
            path == screen ||
            (state is LaunchChoice && path == '/start/import');
        expect(
          launchRedirect(state, path),
          stays ? isNull : screen,
          reason: '$state at $path',
        );
      }
    }
  });

  test('once ready, the first-launch screens lead to the Journal and the '
      'tabs stay where they are', () {
    const ready = LaunchReady();

    expect(launchRedirect(ready, '/journal'), isNull);
    expect(launchRedirect(ready, '/settings'), isNull);
    for (final path in ['/setup', '/welcome', '/start', '/start/import']) {
      expect(launchRedirect(ready, path), '/journal');
    }
  });
}
