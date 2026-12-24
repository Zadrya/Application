// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:zadrya/core/platform/local_notifications.dart';
import 'package:zadrya/navigation/app_link_inbox.dart';

part 'notification_taps.g.dart';

/// Gives the link of a tapped notification to the [AppLinkInbox], in a
/// running app and in one that the tap started
/// (docs/adr/0055-notification-delivery.md, Taps). `ZadryaApp` starts it, once
/// per process. Without it a tap still opens the app.
@Riverpod(keepAlive: true)
Future<void> notificationTaps(Ref ref) async {
  try {
    await ref
        .watch(localNotificationsProvider)
        .listenForTaps(ref.watch(appLinkInboxProvider.notifier).receive);
  } on LocalNotificationsException {
    // The system told nothing: see above.
  }
}
