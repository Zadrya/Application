// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/core/domain/app_link.dart';
import 'package:zadrya/features/onboarding/application/launch_controller.dart';
import 'package:zadrya/navigation/app_link_inbox.dart';

const _experience = 'experience:0197a3c2-1b4d-7e5f-8a6b-0c1d2e3f4a5b';
const _log = 'log-ingestion';

/// A launch that is wherever the test puts it.
class _Launch extends LaunchController {
  @override
  LaunchState build() => const LaunchChecking();

  // A setter would hide that it is the test that moves the launch.
  // ignore: use_setters_to_change_properties
  void moveTo(LaunchState next) => state = next;
}

/// When a link waits, and when it is dropped or refused
/// (docs/adr/0056-deep-links.md, "While the app starts").
void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  late ProviderContainer container;

  setUp(() {
    container = ProviderContainer(
      overrides: [launchControllerProvider.overrideWith(_Launch.new)],
    )..listen(appLinkInboxProvider, (_, _) {}); // as ZadryaApp does
    addTearDown(container.dispose);
  });

  AppLinkInbox inbox() => container.read(appLinkInboxProvider.notifier);
  AppLink? waiting() => container.read(appLinkInboxProvider);
  void moveTo(LaunchState state) =>
      (container.read(launchControllerProvider.notifier) as _Launch).moveTo(
        state,
      );

  const failed = LaunchFailed(
    InitializationStep.key,
    KeyMissingForExistingDatabase(),
  );
  const elsewhere = <LaunchState>[
    LaunchWelcome(),
    LaunchChoice(),
    failed,
    LaunchInitializing(InitializationStep.wipe),
  ];

  test('a link waits until the launch is ready, and is taken once', () {
    expect(inbox().receive(_experience), isTrue);
    for (final state in const [
      LaunchInitializing(),
      LaunchInitializing(InitializationStep.database),
      LaunchReady(),
    ]) {
      moveTo(state);
      expect(waiting(), AppLink.tryParse(_experience), reason: '$state');
    }

    expect(inbox().take(), AppLink.tryParse(_experience));
    expect(inbox().take(), isNull);
  });

  test('a newer link takes the place of the one that waits', () {
    inbox()
      ..receive(_experience)
      ..receive(_log);

    expect(waiting(), const LogIngestionLink());
  });

  test('a text that is not a link is refused, and drops nothing', () {
    inbox().receive(_log);

    expect(inbox().receive('/settings'), isFalse);

    expect(waiting(), const LogIngestionLink());
  });

  for (final state in elsewhere) {
    test('the link is dropped for good, and new ones refused, at $state '
        '${elsewhere.indexOf(state)}', () {
      inbox().receive(_experience);

      moveTo(state);

      expect(waiting(), isNull);
      expect(inbox().receive(_log), isFalse);
      moveTo(const LaunchInitializing());
      moveTo(const LaunchReady());
      expect(waiting(), isNull);
      expect(inbox().receive(_log), isTrue);
    });
  }

  group('the app in the background', () {
    void pass(List<AppLifecycleState> states) =>
        states.forEach(binding.handleAppLifecycleStateChanged);
    const out = [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ];
    const back = [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ];

    setUp(() => pass([AppLifecycleState.resumed]));
    tearDown(binding.resetInternalState);

    test('drops the link that waits when it goes there', () {
      inbox().receive(_log);

      pass(out);

      expect(waiting(), isNull);
    });

    test('keeps the link of the tap that brings it back', () {
      pass(out);
      inbox().receive(_log);

      pass(back);

      expect(waiting(), const LogIngestionLink());
    });

    test('keeps the link when it only loses the focus', () {
      inbox().receive(_log);

      pass([AppLifecycleState.inactive, AppLifecycleState.resumed]);

      expect(waiting(), const LogIngestionLink());
    });
  });

  test('a link of a cold start survives the first states of the app', () {
    binding.resetInternalState();
    addTearDown(binding.resetInternalState);
    inbox().receive(_log);

    const [
      AppLifecycleState.detached,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ].forEach(binding.handleAppLifecycleStateChanged);

    expect(waiting(), const LogIngestionLink());
  });

  test('a wipe from the tabs drops a link that waits there', () {
    moveTo(const LaunchReady());
    inbox().receive(_experience);

    moveTo(const LaunchInitializing(InitializationStep.wipe));

    expect(waiting(), isNull);
  });
}
