// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:zadrya/features/surfaces/data/live_display_port.dart';
import 'package:zadrya/features/surfaces/domain/surface_content.dart';

/// The live display of the system, in memory. It outlives a process of the
/// app.
final class FakeLiveDisplay implements LiveDisplayPort {
  /// What is on the screen; null when there is nothing.
  ActiveContent? shown;

  /// What [look] answers while nothing is [shown].
  LiveDisplayState whenNothing = LiveDisplayState.nothing;

  /// What [look] answers instead, when it is not null.
  LiveDisplayState? state;

  /// Whether the user allows it once asked.
  bool allowsWhenAsked = false;

  @override
  Duration? maxLife;

  /// The name of each call, in order.
  final calls = <String>[];

  /// What a call answers instead of doing its work.
  final results = <String, LiveDisplayResult>{};

  /// The calls that do their work and then answer
  /// [LiveDisplayResult.failed].
  final failsAfterwards = <String>{};

  /// Called at the start of each call, with its name: a test makes it wait,
  /// or throw.
  Future<void>? Function(String call)? onCall;

  /// The user ends it by hand.
  void endByHand({bool isTold = true}) {
    shown = null;
    if (isTold) whenNothing = LiveDisplayState.endedByUser;
  }

  Future<LiveDisplayResult> _call(String call, void Function() work) async {
    calls.add(call);
    await onCall?.call(call);
    if (results[call] case final result?) return result;
    work();
    return failsAfterwards.contains(call)
        ? LiveDisplayResult.failed
        : LiveDisplayResult.done;
  }

  @override
  Future<LiveDisplayState> look() async {
    calls.add('look');
    await onCall?.call('look');
    return state ?? (shown == null ? whenNothing : LiveDisplayState.onShow);
  }

  @override
  Future<void> askPermission() async {
    calls.add('ask');
    await onCall?.call('ask');
    if (allowsWhenAsked) state = null;
  }

  @override
  Future<LiveDisplayResult> start(ActiveContent content) =>
      _call('start', () => shown = content);

  @override
  Future<LiveDisplayResult> update(ActiveContent content) async {
    final result = await _call('update', () {
      if (shown != null) shown = content;
    });
    return result == LiveDisplayResult.done && shown == null
        ? LiveDisplayResult.gone
        : result;
  }

  @override
  Future<LiveDisplayResult> end() => _call('end', () {
    shown = null;
    whenNothing = LiveDisplayState.nothing;
  });
}
