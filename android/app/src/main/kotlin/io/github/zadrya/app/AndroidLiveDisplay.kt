// SPDX-License-Identifier: GPL-3.0-or-later

package io.github.zadrya.app

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.graphics.drawable.Icon
import android.os.Bundle
import android.provider.Settings
import android.widget.RemoteViews

/**
 * The ongoing notification (docs/adr/0064-android-live-notification.md). The thin
 * layer over Android, which no unit test covers: what is done, and when, is
 * decided in [LiveDisplay] and [LiveDisplayRoom].
 *
 * It has a tag and an id that no reminder has, so neither the plugin nor
 * [NotificationDataHandler] removes it with them.
 */
class AndroidLiveDisplay(private val context: Context) : LiveDisplayScreen {
    private val manager
        get() = checkNotNull(context.getSystemService(NotificationManager::class.java))

    override fun isAllowed(): Boolean = manager.areNotificationsEnabled() &&
        manager.getNotificationChannel(CHANNEL)?.importance != NotificationManager.IMPORTANCE_NONE

    // Called only by a start, so the system settings list it only for who wants it.
    override fun createChannel() = manager.createNotificationChannel(
        NotificationChannel(
            CHANNEL,
            context.getString(R.string.live_display_channel),
            NotificationManager.IMPORTANCE_LOW
        ).apply {
            description = context.getString(R.string.live_display_channel_description)
            setShowBadge(false)
        }
    )

    override fun posted(): PostedDisplay? =
        manager.activeNotifications.firstOrNull { it.tag == TAG && it.id == ID }
            ?.notification?.extras
            ?.let {
                PostedDisplay(it.getInt(EXTRA_START), it.getInt(EXTRA_VERSION))
            }

    override fun show(content: SurfaceContent.Active, display: PostedDisplay) {
        val neutral = builder(content, display, R.string.widget_since_entry)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
        val named = content.named
        val notification = if (named == null) {
            neutral.build()
        } else {
            builder(content, display, null)
                .setContentTitle(named.substance)
                .setContentText(context.getString(R.string.widget_since))
                // A Lock Screen set to hide what is private shows the other.
                .setVisibility(Notification.VISIBILITY_PRIVATE)
                .setPublicVersion(neutral.build())
                .apply { opened(content, this) }
                .build()
        }
        manager.notify(TAG, ID, notification)
    }

    override fun cancel() = manager.cancel(TAG, ID)

    override fun life(): String {
        val boots = Settings.Global.getInt(context.contentResolver, Settings.Global.BOOT_COUNT, -1)
        val app = context.packageManager.getPackageInfo(context.packageName, 0)
        return "$boots ${app.lastUpdateTime}"
    }

    private fun builder(content: SurfaceContent.Active, display: PostedDisplay, title: Int?) =
        Notification.Builder(context, CHANNEL)
            .setSmallIcon(R.drawable.ic_notification)
            .apply { if (title != null) setContentTitle(context.getString(title)) }
            // The system counts the time from it by itself.
            .setWhen(content.lastTakenAt)
            .setShowWhen(true)
            .setUsesChronometer(true)
            // Zero or less would mean no end.
            .setTimeoutAfter((content.showUntil - System.currentTimeMillis()).coerceAtLeast(1))
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            // Not on a watch or another screen, which the question does not name.
            .setLocalOnly(true)
            .setContentIntent(AndroidHomeScreen(context).openApp())
            .setDeleteIntent(removal(LiveDisplayReceiver.ACTION_GONE, display.start))
            // Before Android 14 an ongoing notification cannot be swiped away.
            .addAction(
                Notification.Action.Builder(
                    null as Icon?,
                    context.getString(R.string.live_display_remove),
                    removal(LiveDisplayReceiver.ACTION_REMOVE, display.start)
                ).build()
            )
            .addExtras(
                Bundle().apply {
                    putInt(EXTRA_START, display.start)
                    putInt(EXTRA_VERSION, display.version)
                }
            )

    /** What is seen once it is opened: the curve, or only the end in words. */
    private fun opened(content: SurfaceContent.Active, builder: Notification.Builder) {
        val configuration = context.resources.configuration
        val width = configuration.smallestScreenWidthDp
        val home = AndroidHomeScreen(context)
        if (LiveDisplayRoom.planFor(content, width, configuration.fontScale) == null) {
            val since = context.getString(R.string.widget_since)
            builder.style =
                Notification.BigTextStyle().bigText(
                    "$since\n${home.spoken(WidgetSpoken.END, content)}"
                )
            return
        }
        val room = RemoteViews(context.packageName, R.layout.live_display)
        room.addView(R.id.live_display, home.active(content, LiveDisplayRoom.sizeOn(width)))
        builder.setCustomBigContentView(room).style = Notification.DecoratedCustomViewStyle()
    }

    private fun removal(action: String, start: Int): PendingIntent = PendingIntent.getBroadcast(
        context,
        LiveDisplay.requestCode(start),
        Intent(context, LiveDisplayReceiver::class.java).setAction(action)
            .putExtra(EXTRA_START, start),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
    )

    companion object {
        private const val CHANNEL = LiveDisplay.CHANNEL
        private const val TAG = "live_display"

        /** The reminders have those below LocalNotifications.idCount in Dart. */
        private const val ID = 1000
        internal const val EXTRA_START = "io.github.zadrya.app.START"
        private const val EXTRA_VERSION = "io.github.zadrya.app.VERSION"

        fun of(context: Context) = LiveDisplay(
            context.filesDir,
            AndroidLiveDisplay(context),
            NotificationHistory.of(context)
        )
    }
}

/**
 * Hears that the live display is gone, or that its button was tapped, also while
 * the app is closed. It runs without Flutter and never opens the database.
 */
class LiveDisplayReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val byUser = when (intent.action) {
            ACTION_REMOVE -> true
            ACTION_GONE -> false
            else -> return
        }
        val start = intent.getIntExtra(AndroidLiveDisplay.EXTRA_START, 0)
        val app = context.applicationContext
        val pending = goAsync()
        LiveDisplayHandler.QUEUE.execute {
            // Nobody to tell: the app asks when it is next shown.
            runCatching { AndroidLiveDisplay.of(app).removed(start, byUser) }
            pending.finish()
        }
    }

    companion object {
        /** From the system: swiped away, or at its end. */
        const val ACTION_GONE = "io.github.zadrya.app.LIVE_DISPLAY_GONE"

        /** From the button of the notification. */
        const val ACTION_REMOVE = "io.github.zadrya.app.REMOVE_LIVE_DISPLAY"
    }
}
