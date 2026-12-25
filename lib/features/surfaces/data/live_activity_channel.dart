// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/services.dart';
import 'package:zadrya/features/surfaces/data/live_display_port.dart';
import 'package:zadrya/features/surfaces/domain/surface_content.dart';
import 'package:zadrya/features/surfaces/domain/surface_content_codec.dart';

/// The Live Activity of iOS, through `ios/Runner/LiveActivity.swift`
/// (docs/adr/0057-ios-widget-extension.md, The Live Activity).
///
/// The Swift side runs the calls in order and answers with the name of a
/// [LiveDisplayState] or a [LiveDisplayResult]. Any other answer, or none, is
/// [LiveDisplayState.unknown] or [LiveDisplayResult.failed]: it never reads as
/// "nothing is on show" nor as "done".
final class LiveActivityChannel implements LiveDisplayPort {
  /// Creates the port.
  const new();

  /// The platform channel, also named in the Swift file.
  static const channelName = 'io.github.zadrya.app/live_activity';

  static const _channel = MethodChannel(channelName);

  /// iOS ends a Live Activity after eight hours, and may leave it on the Lock
  /// Screen for up to four more, where it does not change any more. This is a
  /// little less: one that is gone before its longest life counts as ended by
  /// hand and stays away, so the system must never seem to be early.
  @override
  Duration get maxLife => const Duration(hours: 7, minutes: 45);

  @override
  Future<LiveDisplayState> look() async =>
      LiveDisplayState.values.asNameMap()[await _answer('look')] ??
      LiveDisplayState.unknown;

  /// iOS asks by itself, on the Lock Screen, under the first ones it shows.
  @override
  Future<void> askPermission() async {}

  @override
  Future<LiveDisplayResult> start(ActiveContent content) =>
      _result('start', encodeSurfaceContent(content));

  @override
  Future<LiveDisplayResult> update(ActiveContent content) =>
      _result('update', encodeSurfaceContent(content));

  @override
  Future<LiveDisplayResult> end() => _result('end');

  Future<LiveDisplayResult> _result(String method, [Uint8List? bytes]) async =>
      LiveDisplayResult.values.asNameMap()[await _answer(method, bytes)] ??
      LiveDisplayResult.failed;

  Future<String?> _answer(String method, [Uint8List? bytes]) async {
    try {
      final answer = await _channel.invokeMethod<Object>(method, bytes);
      return answer is String ? answer : null;
    } on PlatformException {
      // Never its text.
      return null;
    } on MissingPluginException {
      return null;
    }
  }
}
