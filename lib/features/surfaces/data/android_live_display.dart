// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/services.dart';
import 'package:zadrya/core/platform/local_notifications.dart';
import 'package:zadrya/features/surfaces/data/live_display_port.dart';
import 'package:zadrya/features/surfaces/domain/surface_content.dart';
import 'package:zadrya/features/surfaces/domain/surface_content_codec.dart';

/// The Android [LiveDisplayPort]: an ongoing notification, over a platform
/// channel answered in `LiveDisplay.kt`
/// (docs/adr/0064-android-live-notification.md).
///
/// The content crosses the channel as the bytes of ADR 0053, and is written to
/// no file. An error of the platform is an answer without its text.
final class AndroidLiveDisplay implements LiveDisplayPort {
  /// Creates the port. [_ask] asks the user to allow notifications: the
  /// question is the same as that of the reminders.
  new({this._ask = _askForNotifications});

  /// The name of the platform channel, shared with the native handler.
  static const channelName = 'io.github.zadrya.app/live_display';

  static const _channel = MethodChannel(channelName);

  final Future<void> Function() _ask;

  static Future<void> _askForNotifications() =>
      PluginLocalNotifications().ask();

  /// The system takes it away at the end of its content, and never before.
  @override
  Duration? get maxLife => null;

  @override
  Future<LiveDisplayState> look() async =>
      LiveDisplayState.values.asNameMap()[await _call('look')] ??
      LiveDisplayState.unknown;

  @override
  Future<void> askPermission() => _ask();

  @override
  Future<LiveDisplayResult> start(ActiveContent content) =>
      _result('start', content);

  @override
  Future<LiveDisplayResult> update(ActiveContent content) =>
      _result('update', content);

  @override
  Future<LiveDisplayResult> end() => _result('end');

  Future<LiveDisplayResult> _result(
    String method, [
    ActiveContent? content,
  ]) async =>
      LiveDisplayResult.values.asNameMap()[await _call(
        method,
        content == null ? null : encodeSurfaceContent(content),
      )] ??
      LiveDisplayResult.failed;

  static Future<Object?> _call(String method, [Uint8List? content]) async {
    try {
      return await _channel.invokeMethod<Object?>(method, content);
    } on Exception {
      return null;
    }
  }
}
