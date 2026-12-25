// SPDX-License-Identifier: GPL-3.0-or-later

package io.github.zadrya.app

import android.app.AlarmManager
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import com.dexterous.flutterlocalnotifications.ScheduledNotificationReceiver
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Removes what flutter_local_notifications can leave behind: alarms it does
 * not list, the preferences in which it keeps the text of the pending
 * notifications, and names in the notification history
 * (docs/adr/0055-notification-delivery.md). Dart calls it through
 * `LocalNotifications`.
 *
 * It stays on the main thread, where the plugin writes that file too.
 */
class NotificationDataHandler(private val context: Context) : MethodChannel.MethodCallHandler {
    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "cancelAlarms" -> result.success(cancelAlarms(call.arguments as Int))

            "cancelFrom" -> {
                val first = call.arguments as Int
                // The alarms first: one could show its notification meanwhile.
                val found = cancelAlarms(first)
                for (id in first until ID_COUNT) notifications.cancel(id)
                // Names are hidden, now or since an earlier process: Dart asks for
                // this at every start until none is left. The live display has a
                // queue of its own and is not waited for.
                val app = context.applicationContext
                LiveDisplayHandler.QUEUE.execute {
                    runCatching { AndroidLiveDisplay.of(app).namesHidden() }
                }
                history.namesHidden(REMINDERS)
                result.success(found)
            }

            // Android 11 keeps a history and has no way to delete from it.
            "historyStays" ->
                result.success(Build.VERSION.SDK_INT == Build.VERSION_CODES.R)

            "willName" -> {
                history.willName(REMINDERS)
                result.success(true)
            }

            "clear" -> {
                cancelAlarms(0)
                // Not cancelAll(): the live display is not a reminder.
                for (id in 0 until ID_COUNT) notifications.cancel(id)
                // The plugin writes with apply(), which reaches the disk
                // later. commit() runs after those writes, so none can bring
                // the file back once it is deleted. Only whether the file is
                // gone matters.
                val preferences = context.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE)
                preferences.edit().clear().commit()
                val isGone = context.deleteSharedPreferences(PREFERENCES)
                // Only in the wipe. Turning the reminders off must not take the
                // history and what is snoozed, nor hide that the user blocked
                // the channel.
                if (call.arguments == true) history.wiped(REMINDERS)
                result.success(isGone)
            }

            else -> result.notImplemented()
        }
    }

    private val history get() = NotificationHistory.of(context)

    private val notifications get() = context.getSystemService(NotificationManager::class.java)

    /**
     * Cancels the alarm of every id from [first] and returns how many there
     * were. The plugin sets an alarm, which holds the text, before it writes
     * the list it cancels alarms from. A process killed in between leaves an
     * alarm that only its id finds.
     */
    private fun cancelAlarms(first: Int): Int {
        val alarms = context.getSystemService(AlarmManager::class.java)
        val intent = Intent(context, ScheduledNotificationReceiver::class.java)
        val flags = PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE
        return (first until ID_COUNT).count { id ->
            val alarm = PendingIntent.getBroadcast(context, id, intent, flags)
            alarm?.let {
                alarms.cancel(it)
                it.cancel()
            }
            alarm != null
        }
    }

    companion object {
        const val CHANNEL = "io.github.zadrya.app/notification_data"

        // The Android channel of PluginLocalNotifications in Dart.
        private const val REMINDERS = "reminders"

        // LocalNotifications.idCount in Dart.
        private const val ID_COUNT = 256

        // SCHEDULED_NOTIFICATIONS of the plugin, which is private. Never
        // another name: the encrypted database key is in shared_prefs too.
        private const val PREFERENCES = "scheduled_notifications"
    }
}
