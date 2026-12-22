// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'work_in_flight.g.dart';

/// Ends the work of one feature that writes files or the database: it
/// cancels what it can and completes once nothing of it can write any more.
///
/// It cancels, and reads any provider it needs, before its first await: the
/// launch leaves the tabs right after the call. It can be called again while
/// an earlier call still waits, and must then wait for the same work.
typedef StopWork = Future<void> Function();

/// The work of every feature that must end before the wipe of all data
/// deletes anything (docs/adr/0043-wiping-all-data.md, "Work in flight ends
/// before step 1"), so that the wipe does not know the features.
///
/// A feature that writes files, or holds journal data outside the database,
/// - registers its [StopWork] in the `build` of the notifier that runs the
///   work, through which all of that work goes;
/// - starts nothing while [isHeld].
final class WorkInFlight {
  /// Creates the registry.
  new({this.timeout = const Duration(seconds: 10)});

  /// How long [stopAll] waits for the work of a feature.
  final Duration timeout;

  final _stops = <StopWork>[];
  bool _held = false;

  /// Whether a wipe is under way: no feature starts work that writes.
  bool get isHeld => _held;

  /// Adds [stop] until the returned function is called, which is only right
  /// once the feature has no work left.
  void Function() register(StopWork stop) {
    _stops.add(stop);
    return () => _stops.remove(stop);
  }

  /// Holds new work back until [release], stops all work, and completes when
  /// it has ended. False when that is not certain: a stop threw, or did not
  /// complete within [timeout]. It never throws, and may be called again to
  /// find out whether the work has ended since.
  Future<bool> stopAll() async {
    _held = true;
    final ended = await Future.wait([
      for (final stop in [..._stops]) _ends(stop),
    ]);
    return ended.every((ended) => ended);
  }

  Future<bool> _ends(StopWork stop) async {
    try {
      await stop().timeout(timeout);
      return true;
    } on Object {
      return false;
    }
  }

  /// Lets features work again: the wipe is over.
  void release() => _held = false;
}

/// The one [WorkInFlight] of the app.
@Riverpod(keepAlive: true)
WorkInFlight workInFlight(Ref ref) => WorkInFlight();
