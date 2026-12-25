// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:zadrya/core/platform/local_notifications.dart';

part 'notification_history.g.dart';

/// Whether the system can keep a history of past notifications that no app can
/// delete: only Android 11 does (docs/adr/0055-notification-delivery.md, "The
/// notification history"). It does not say that the user turned it on, which
/// an app cannot know. False when the app cannot tell.
@Riverpod(keepAlive: true)
Future<bool> notificationHistoryStays(Ref ref) async {
  if (defaultTargetPlatform != TargetPlatform.android) return false;
  const channel = MethodChannel(PluginLocalNotifications.channelName);
  try {
    return await channel.invokeMethod<bool>('historyStays') ?? false;
  } on Object {
    return false;
  }
}
