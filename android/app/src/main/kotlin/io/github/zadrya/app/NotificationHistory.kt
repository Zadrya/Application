// SPDX-License-Identifier: GPL-3.0-or-later

package io.github.zadrya.app

import android.app.NotificationManager
import android.content.Context
import android.os.Build
import java.io.File
import java.nio.file.Files

/** The notification channels of the system. */
interface NotificationChannels {
    /**
     * Deletes [channel], with its history and everything on show in it. One that
     * [isKept] is made again at once: the system gives it back the choices of the
     * user, and a block is only known while the channel is there.
     */
    fun clear(channel: String, isKept: Boolean)
}

/**
 * Takes the names out of the notification history of Android, which keeps the
 * title and the text of every notification for a day once the user turned it on,
 * and forgets them only with their channel
 * (docs/adr/0055-notification-delivery.md, "The notification history").
 *
 * A file in the private storage at [base] says for each channel that a name may
 * have been in it, so that names that were hidden are removed also by a later
 * process, and a channel without one is left alone. It is empty until names are
 * hidden while the channel cannot be cleared yet.
 */
class NotificationHistory(base: File, private val channels: NotificationChannels) {
    private val named = File(base, "named-channels")

    /** To call before a name is given to [channel]. Throws if it cannot be noted. */
    fun willName(channel: String) {
        val note = File(named, channel)
        if (note.exists() && note.length() == 0L) return
        Files.createDirectories(named.toPath())
        Files.write(note.toPath(), ByteArray(0))
    }

    /** Names are hidden, but one is still on show in [channel]: [ended] clears it. */
    fun namesHiddenOnShow(channel: String) {
        val note = File(named, channel)
        if (note.exists()) Files.write(note.toPath(), ByteArray(1))
    }

    /** Nothing is on show in [channel] any more: clears it if that had to wait. */
    fun ended(channel: String) {
        if (File(named, channel).length() > 0) namesHidden(channel)
    }

    /** Names are hidden: clears [channel] if a name may have been in it. */
    fun namesHidden(channel: String) {
        val note = File(named, channel)
        if (!note.exists()) return
        channels.clear(channel, isKept = true)
        // Last: a process that ends before it does this again.
        Files.deleteIfExists(note.toPath())
    }

    /**
     * In the wipe: clears [channel] for good, whatever is known of it. The caller
     * has cancelled what is on show. If the system refuses to delete the channel,
     * the history stays for a day, which must not lock the user out of the app.
     */
    fun wiped(channel: String) {
        try {
            channels.clear(channel, isKept = false)
        } catch (_: RuntimeException) {
            // See above.
        }
        Files.deleteIfExists(File(named, channel).toPath())
    }

    companion object {
        fun of(context: Context) =
            NotificationHistory(context.filesDir, AndroidNotificationChannels(context))
    }
}

/** The thin layer over Android, which no unit test covers. */
class AndroidNotificationChannels(private val context: Context) : NotificationChannels {
    override fun clear(channel: String, isKept: Boolean) {
        // Android 11 has a history too, and does not delete it with the channel,
        // so there what is on show may stay.
        if (isKept && Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return
        val manager = checkNotNull(context.getSystemService(NotificationManager::class.java))
        val was = manager.getNotificationChannel(channel) ?: return
        manager.deleteNotificationChannel(channel)
        if (isKept) manager.createNotificationChannel(was)
    }
}
