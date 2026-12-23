// SPDX-License-Identifier: GPL-3.0-or-later

package io.github.zadrya.app

import android.app.AlarmManager
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import com.dexterous.flutterlocalnotifications.ScheduledNotificationReceiver
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Removes every notification of the app, and the preferences in which
 * flutter_local_notifications keeps the text of the pending ones
 * (docs/adr/0055-notification-delivery.md). Dart calls it through
 * `LocalNotifications.cancelAll`.
 *
 * It stays on the main thread, where the plugin writes that file too.
 */
class NotificationDataHandler(private val context: Context) : MethodChannel.MethodCallHandler {
    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        if (call.method != "clear") {
            result.notImplemented()
            return
        }
        context.getSystemService(NotificationManager::class.java).cancelAll()
        cancelAlarms()
        // The plugin writes with apply(), which reaches the disk later.
        // commit() runs after those writes, so none can bring the file back
        // once it is deleted. Only whether the file is gone matters.
        context.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE).edit().clear().commit()
        result.success(context.deleteSharedPreferences(PREFERENCES))
    }

    /**
     * The plugin sets an alarm, which holds the text, before it writes the
     * list it cancels alarms from. A process killed in between leaves an
     * alarm that only its id finds.
     */
    private fun cancelAlarms() {
        val alarms = context.getSystemService(AlarmManager::class.java)
        val intent = Intent(context, ScheduledNotificationReceiver::class.java)
        val flags = PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE
        for (id in 0 until ID_COUNT) {
            PendingIntent.getBroadcast(context, id, intent, flags)?.let {
                alarms.cancel(it)
                it.cancel()
            }
        }
    }

    companion object {
        const val CHANNEL = "io.github.zadrya.app/notification_data"

        // LocalNotifications.idCount in Dart.
        private const val ID_COUNT = 256

        // SCHEDULED_NOTIFICATIONS of the plugin, which is private. Never
        // another name: the encrypted database key is in shared_prefs too.
        private const val PREFERENCES = "scheduled_notifications"
    }
}
