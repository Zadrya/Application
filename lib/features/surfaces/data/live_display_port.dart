// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/foundation.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:zadrya/features/surfaces/data/live_activity_channel.dart';
import 'package:zadrya/features/surfaces/domain/live_display_rule.dart';
import 'package:zadrya/features/surfaces/domain/surface_content.dart';

export 'package:zadrya/features/surfaces/domain/live_display_rule.dart'
    show LiveDisplayState;

part 'live_display_port.g.dart';

/// What came of asking the system for something.
enum LiveDisplayResult {
  /// It is done.
  done,

  /// The user does not let the app show one, in the system's settings. The app
  /// still ends what may be on the screen.
  notAllowed,

  /// The system refused for a reason of its own: the app is not in the
  /// foreground, or too many are on show. What was on show is as it was.
  refused,

  /// There was none to change: it ended meanwhile.
  gone,

  /// Something failed. What is on show, if anything, is not known.
  failed,
}

/// The live display of the system: the Live Activity of iOS, the ongoing
/// notification of Android (docs/adr/0062-live-display.md, "The port").
///
/// At most one is on show. An implementation
/// - draws a content as docs/adr/0053-content-of-surfaces-outside-the-app.md
///   says, with its own neutral texts, and never says that nothing is active;
/// - gives the content to the system and to nobody else: no push, no file and
///   no log;
/// - has the system end it at [ActiveContent.showUntil] without the app, or
///   where it cannot (iOS) marks it as out of date from then on;
/// - gives it no link: a tap opens the app;
/// - answers a call only when nothing of it is left to be done, and runs the
///   calls in the order they came.
///
/// No call throws for a reason the system gives: it is a [LiveDisplayResult].
abstract interface class LiveDisplayPort {
  /// The implementation of [platform], by default the one the app runs on.
  /// That of Android (docs/adr/0064-android-live-notification.md) is not
  /// connected yet, so nothing is asked or shown there.
  factory forPlatform([TargetPlatform? platform]) =>
      switch (platform ?? defaultTargetPlatform) {
        TargetPlatform.iOS => const LiveActivityChannel(),
        _ => const NoLiveDisplay(),
      };

  /// How long the system lets one live, or null when it sets no limit. It has
  /// a margin: the system never ends one earlier than this after its [start],
  /// or the app takes it for one that was ended by hand.
  Duration? get maxLife;

  /// What the system says now, about one of an earlier process too.
  ///
  /// - [LiveDisplayState.notAllowed] also means that nothing of the app is on
  ///   the screen. While something may be, the answer is what is there.
  /// - [LiveDisplayState.endedByUser] only when that is certain, and only
  ///   after the permission was checked: one that is gone because it was taken
  ///   away is [LiveDisplayState.notAllowed].
  ///   It stays the answer until the next [start] or [end].
  /// - [LiveDisplayState.endedBySystem] when that is certain, whether the ended
  ///   one can still be seen or not: the system ended it, the phone restarted
  ///   or the app was updated. It stays the answer until the next [start] or
  ///   [end].
  /// - An implementation that cannot tell why it is gone says
  ///   [LiveDisplayState.nothing], and never guesses. Before the end of the
  ///   content, and before [maxLife], that is read as ended by hand: no other
  ///   one starts until the next dose.
  Future<LiveDisplayState> look();

  /// Asks the user to allow it, where the system has such a question and still
  /// lets the app ask.
  Future<void> askPermission();

  /// Shows [content] in a new one, which lives from now on, and ends any other
  /// once it is on show. [LiveDisplayResult.refused] leaves the others as they
  /// were, [LiveDisplayResult.notAllowed] leaves none, and after
  /// [LiveDisplayResult.failed] only [look] tells what is there.
  Future<LiveDisplayResult> start(ActiveContent content);

  /// Shows [content] in the one that is on show, also one of an earlier
  /// process, without a sound.
  ///
  /// [LiveDisplayResult.gone] can miss one that is ended at that very moment:
  /// the answer is then [LiveDisplayResult.done], and the next [look] tells.
  Future<LiveDisplayResult> update(ActiveContent content);

  /// Ends every one, also of an earlier process, and takes it off the screen
  /// at once. None to end is [LiveDisplayResult.done].
  Future<LiveDisplayResult> end();
}

/// The port where the app has no live display: it shows nothing.
final class NoLiveDisplay implements LiveDisplayPort {
  /// Creates the port.
  const new();

  @override
  Duration? get maxLife => null;

  @override
  Future<LiveDisplayState> look() async => LiveDisplayState.unsupported;

  @override
  Future<void> askPermission() async {}

  @override
  Future<LiveDisplayResult> start(ActiveContent content) async =>
      LiveDisplayResult.refused;

  @override
  Future<LiveDisplayResult> update(ActiveContent content) async =>
      LiveDisplayResult.gone;

  @override
  Future<LiveDisplayResult> end() async => LiveDisplayResult.done;
}

/// The app's [LiveDisplayPort]; tests override it.
@Riverpod(keepAlive: true)
LiveDisplayPort liveDisplayPort(Ref ref) => LiveDisplayPort.forPlatform();
