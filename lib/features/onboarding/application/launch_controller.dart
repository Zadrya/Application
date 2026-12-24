// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:meta/meta.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:zadrya/core/platform/app_icon.dart';
import 'package:zadrya/core/platform/backup_exclusion.dart';
import 'package:zadrya/core/platform/local_notifications.dart';
import 'package:zadrya/core/platform/lost_pick_data.dart';
import 'package:zadrya/core/security/database_key_manager.dart';
import 'package:zadrya/core/security/secure_storage_key_store.dart';
import 'package:zadrya/core/work/work_in_flight.dart';
import 'package:zadrya/features/onboarding/data/platform_initialization_ports.dart';
import 'package:zadrya/features/onboarding/domain/first_launch_initializer.dart';
import 'package:zadrya/features/surfaces/data/live_display_port.dart';
import 'package:zadrya/features/surfaces/data/surface_store.dart';

export 'package:zadrya/features/onboarding/domain/first_launch_initializer.dart'
    show
        InitializationStep,
        WipeCancelled,
        WipeCompleted,
        WipeNotStarted,
        WipeOutcome,
        WipeStep,
        WipeUnfinished,
        wipeConfirmationMatches;
export 'package:zadrya/features/onboarding/domain/initialization_failure.dart';

part 'launch_controller.g.dart';

/// Where the app is between its start and the five tabs (docs/SPEC.md,
/// UC-01). The router shows the screen of each state (ADR 0013).
@immutable
sealed class LaunchState {
  const new();
}

/// The start-up check is running, or has not started yet.
final class LaunchChecking extends LaunchState {
  /// Creates the state.
  const new();
}

/// The welcome screen: age confirmation and the harm reduction notice.
final class LaunchWelcome extends LaunchState {
  /// Creates the state.
  const new();
}

/// The initialization is running; [step] is the step under way.
final class LaunchInitializing extends LaunchState {
  /// Creates the state.
  const new([this.step]);

  /// The step under way, once the first one started.
  final InitializationStep? step;
}

/// The choice between importing and starting fresh.
final class LaunchChoice extends LaunchState {
  /// Creates the state.
  const new();
}

/// Everything is ready and the onboarding is done: the five tabs.
final class LaunchReady extends LaunchState {
  /// Creates the state.
  const new();
}

/// The initialization stopped at [step] because of [failure].
final class LaunchFailed extends LaunchState {
  /// Creates the state.
  const new(this.step, this.failure, {this.wipePending = false});

  /// Where it stopped.
  final InitializationStep step;

  /// Why; the screen shows its message and a retry if it can help.
  final InitializationFailure failure;

  /// Whether the start found a wipe left part way and could not finish it.
  /// False when it could not even read whether there was one: [step] is the
  /// wipe then too, but nobody may have asked for a wipe.
  final bool wipePending;
}

/// The operations the initialization runs on: the platform's in the app,
/// overridden in tests.
@Riverpod(keepAlive: true)
InitializationPorts initializationPorts(Ref ref) {
  final ports = PlatformInitializationPorts(
    keys: DatabaseKeyManager(SecureStorageKeyStore()),
    backup: BackupExclusion.forPlatform(),
    lostPick: ref.watch(lostPickDataProvider),
    notifications: ref.watch(localNotificationsProvider),
    surfaces: ref.watch(surfaceStoreProvider),
    appIcon: ref.watch(appIconSwitcherProvider),
    liveDisplay: ref.watch(liveDisplayPortProvider),
  );
  ref.onDispose(ports.close);
  return ports;
}

/// The outcome of the last wipe, until the user has been told
/// (docs/adr/0043-wiping-all-data.md, "The screen"); null when there is
/// nothing to tell. The screen that asked for the wipe is gone by then, so
/// the screens where the start can end show it.
@Riverpod(keepAlive: true)
class LastWipe extends _$LastWipe {
  @override
  WipeOutcome? build() => null;

  /// Records [outcome], for the screens to tell.
  // A setter would read as if the widgets could set it.
  // ignore: use_setters_to_change_properties
  void tell(WipeOutcome outcome) => state = outcome;

  /// The user has been told, or a new wipe starts.
  void dismiss() => state = null;
}

/// Drives the app from its start to the five tabs.
///
/// At start: when no database exists this is a first launch (or an iOS
/// reinstall) and the welcome screen comes first, before any key is created;
/// otherwise the whole initialization runs again, as a check, and a completed
/// onboarding goes straight to the tabs. After the welcome screen the
/// initialization runs, then the choice screen, whose "Start fresh"
/// records the onboarding (ADR 0013), as an import does (ADR 0051).
@Riverpod(keepAlive: true)
class LaunchController extends _$LaunchController {
  late InitializationPorts _ports;
  late FirstLaunchInitializer _machine;
  late WorkInFlight _work;
  bool _welcomeConfirmed = false;
  bool _busy = false;
  Future<void> Function()? _retry;

  @override
  LaunchState build() {
    _ports = ref.watch(initializationPortsProvider);
    _work = ref.watch(workInFlightProvider);
    _machine = FirstLaunchInitializer(_ports, endWork: _work.stopAll);
    _welcomeConfirmed = false;
    _busy = false;
    unawaited(Future.microtask(() => _guard(_start)));
    return const LaunchChecking();
  }

  /// The user confirmed their age and read the notice: run the
  /// initialization.
  Future<void> confirmWelcome() async {
    if (state is! LaunchWelcome) return;
    ref.read(lastWipeProvider.notifier).dismiss();
    _welcomeConfirmed = true;
    await _guard(() async {
      // The user has seen the outcome on the screen before this.
      await _ports.forgetCompletedWipe();
      await _initialize();
    });
  }

  /// "Start fresh": record the onboarding and open the tabs.
  Future<void> startFresh() async {
    if (state is! LaunchChoice) return;
    await _guard(_completeOnboarding);
  }

  /// Ends the onboarding with an import (docs/adr/0051-onboarding-import.md):
  /// [commit] writes the imported data and calls `markDone` in one
  /// transaction, and says whether it was committed. If it was, the launch
  /// goes to the tabs, or to its failure when the marker of the onboarding
  /// cannot be removed; the retry then removes it. If not, the choice stays.
  ///
  /// False when the launch is not at the choice, or another action runs:
  /// [commit] was not called then, so no import skips the welcome screen. What
  /// [commit] throws is thrown on, with nothing recorded.
  ///
  /// [commit] is called before the first await, so that whoever stops the
  /// write finds it under way.
  Future<bool> finishWithImport(
    Future<bool> Function(Future<void> Function() markDone) commit,
  ) async {
    if (state is! LaunchChoice || _busy) return false;
    _busy = true;
    var committed = false;
    try {
      final result = await _machine.completeOnboardingWith(
        (markDone) async => committed = await commit(markDone),
      );
      if (result != null) _onboarded(result);
    } on Object catch (error) {
      if (!committed) rethrow;
      // Only the type, as in _guard.
      _fail(
        InitializationStep.onboarding,
        StorageFailed('unexpected ${error.runtimeType}'),
        _completeOnboarding,
      );
    } finally {
      _busy = false;
    }
    return true;
  }

  /// Wipes all data (docs/SPEC.md, UC-14; docs/adr/0043-wiping-all-data.md),
  /// once the user has confirmed it, and returns the outcome, which
  /// [LastWipe] keeps for the screens to tell.
  ///
  /// Allowed when the launch is ready (from Settings) and when it failed
  /// (the way out of a journal that cannot be read, ADR 0061). First every
  /// feature stops the work that writes files or the database
  /// ([WorkInFlight]), and none may start any until the start finds no wipe
  /// pending; the launch leaves the tabs, so `appDatabaseProvider` and every
  /// provider over it stop serving the database; then the database is closed
  /// and the wipe runs; then the start runs again from scratch. A completed
  /// wipe ends on the welcome screen; a cancelled one goes back to the tabs,
  /// with the data intact; an unfinished one is finished by that start, and is
  /// then reported as completed, or stops at its failure with a retry. From the
  /// failure of a journal that cannot be read, the wipe does not start if what
  /// was lost is back or cannot be confirmed (ADR 0061), and the start then
  /// opens the journal or says why it cannot.
  ///
  /// Throws [StateError] in any other state, or while another action runs.
  Future<WipeOutcome> wipeAllData() async {
    if (state is! LaunchReady && state is! LaunchFailed) {
      throw StateError('the wipe needs a ready or a failed launch');
    }
    if (_busy) throw StateError('another launch action is running');
    _busy = true;
    final loss = switch (state) {
      LaunchFailed(:final failure) => failure.journalLoss,
      _ => null,
    };
    ref.read(lastWipeProvider.notifier).dismiss();
    // Before the launch leaves the tabs: the stops still read the providers
    // that end with them.
    final workEnded = _work.stopAll();
    final wipe = DataWipe(_ports, endWork: () => workEnded);
    var step = WipeStep.closeDatabase;
    WipeOutcome? outcome;
    try {
      _set(const LaunchInitializing(InitializationStep.wipe));
      outcome = await wipe.wipe(loss: loss, onStep: (next) => step = next);
      // Before the start, which can bring the tabs back.
      _tell(outcome);
      _welcomeConfirmed = false;
      _machine = FirstLaunchInitializer(_ports, endWork: _work.stopAll);
      await _start(onWipeFinished: (finished) => outcome = finished);
    } on Object catch (error) {
      // Only the type, as in _guard. The start finishes whatever the wipe
      // left, so it is the retry.
      final failure = StorageFailed('unexpected ${error.runtimeType}');
      if (outcome == null) {
        outcome = await wipe.interrupted(step, failure);
        _tell(outcome!);
      }
      _fail(InitializationStep.wipe, failure, _start);
    } finally {
      _busy = false;
    }
    return outcome!;
  }

  /// Runs the failed operation again, when its failure allows a retry.
  Future<void> retry() async {
    final current = state;
    final again = _retry;
    if (current is! LaunchFailed || !current.failure.canRetry) return;
    if (again == null) return;
    await _guard(again);
  }

  /// Runs the start. [onWipeFinished] is told the outcome of a wipe that was
  /// pending and that it finished.
  Future<void> _start({
    void Function(WipeCompleted outcome)? onWipeFinished,
  }) async {
    // Before anything else, so that a wipe left part way never meets a new
    // key, and its end is a first launch (ADR 0043).
    var wipePending = false;
    final wipeFailed = await _machine.finishPendingWipe(
      onStep: (step) {
        wipePending = true;
        _set(LaunchInitializing(step));
      },
      onFinished: (outcome) {
        _tell(outcome);
        onWipeFinished?.call(outcome);
      },
    );
    if (wipeFailed != null) {
      _fail(
        wipeFailed.step,
        wipeFailed.failure,
        _start,
        wipePending: wipePending,
      );
      return;
    }
    // No wipe is pending any more, whatever its outcome was.
    _work.release();
    final bool exists;
    try {
      exists = await _ports.databaseExists();
    } on InitializationFailure catch (failure) {
      _fail(InitializationStep.key, failure, _start);
      return;
    }
    if (!exists) {
      await _welcome();
      return;
    }
    await _initialize();
  }

  Future<void> _initialize() async {
    _set(const LaunchInitializing());
    var wipePending = false;
    final result = await _machine.initialize(
      onStep: (step) {
        wipePending = step == InitializationStep.wipe;
        _set(LaunchInitializing(step));
      },
    );
    switch (result) {
      case InitializationReady(onboardingDone: true):
        _set(const LaunchReady());
      case InitializationReady() when _welcomeConfirmed:
        _set(const LaunchChoice());
      case InitializationReady():
        await _welcome();
      case InitializationFailed(:final step, :final failure):
        _fail(step, failure, _initialize, wipePending: wipePending);
    }
  }

  /// Ends the start on the welcome screen, and tells the outcome of a wipe
  /// that an earlier process may not have shown. Android closes the app a
  /// moment after a wipe changed its icon back: that is told until the user
  /// goes on (ADR 0059). That something of the widgets may be left is
  /// told at every start, as long as it is so, until the onboarding is done
  /// (ADR 0057).
  Future<void> _welcome() async {
    if (ref.mounted && ref.read(lastWipeProvider) == null) {
      final left = await _ports.oldWidgetRemains();
      if (left != WidgetRemains.none || await _ports.wasWipeCompleted()) {
        _tell(WipeCompleted(left: left));
      }
    }
    _set(const LaunchWelcome());
  }

  Future<void> _completeOnboarding() async =>
      _onboarded(await _machine.completeOnboarding());

  void _onboarded(InitializationResult result) {
    switch (result) {
      case InitializationReady():
        _set(const LaunchReady());
      case InitializationFailed(:final step, :final failure):
        _fail(step, failure, _completeOnboarding);
    }
  }

  /// Runs [action] once at a time, and turns an unexpected error into a
  /// failure on screen rather than a start-up that never ends.
  Future<void> _guard(Future<void> Function() action) async {
    if (_busy) return;
    _busy = true;
    try {
      await action();
    } on Object catch (error) {
      final step = switch (state) {
        LaunchInitializing(:final step?) => step,
        LaunchChoice() => InitializationStep.onboarding,
        _ => InitializationStep.key,
      };
      // Only the type: the text of an arbitrary error could hold anything,
      // including a SQLite statement with the key (ADR 0009).
      _fail(step, StorageFailed('unexpected ${error.runtimeType}'), action);
    } finally {
      _busy = false;
    }
  }

  void _fail(
    InitializationStep step,
    InitializationFailure failure,
    Future<void> Function() retry, {
    bool wipePending = false,
  }) {
    _retry = retry;
    _set(LaunchFailed(step, failure, wipePending: wipePending));
  }

  void _tell(WipeOutcome outcome) {
    if (ref.mounted) ref.read(lastWipeProvider.notifier).tell(outcome);
  }

  void _set(LaunchState next) {
    if (ref.mounted) state = next;
  }
}
