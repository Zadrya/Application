// SPDX-License-Identifier: GPL-3.0-or-later

package io.github.zadrya.app

import android.app.Activity
import android.content.Context
import android.content.ContextWrapper
import io.flutter.plugin.common.BinaryMessenger
import java.nio.ByteBuffer
import org.testng.Assert.assertEquals
import org.testng.Assert.assertTrue
import org.testng.annotations.Test

class PlatformChannelsTest {
    /** A name that Dart asks and nobody answers fails only on a device. */
    @Test
    fun `registers every channel of the app`() {
        val messenger = RecordingMessenger()

        PlatformChannels.register(messenger, FakeActivity())

        assertEquals(
            messenger.answered,
            setOf(
                "io.github.zadrya.app/time_zone",
                "io.github.zadrya.app/lost_pick",
                "io.github.zadrya.app/notification_data",
                "io.github.zadrya.app/secure_screen",
                "io.github.zadrya.app/surfaces"
            )
        )
        // The others need the main thread: see each handler.
        assertEquals(messenger.inBackground, setOf("io.github.zadrya.app/surfaces"))
    }
}

private class FakeActivity : Activity() {
    override fun getApplicationContext(): Context = ContextWrapper(null)
}

private class RecordingMessenger : BinaryMessenger {
    val answered = mutableSetOf<String>()
    val inBackground = mutableSetOf<String>()

    override fun setMessageHandler(
        channel: String,
        handler: BinaryMessenger.BinaryMessageHandler?
    ) {
        setMessageHandler(channel, handler, null)
    }

    override fun setMessageHandler(
        channel: String,
        handler: BinaryMessenger.BinaryMessageHandler?,
        taskQueue: BinaryMessenger.TaskQueue?
    ) {
        if (handler != null) answered += channel
        if (taskQueue != null) inBackground += channel
    }

    override fun makeBackgroundTaskQueue(
        options: BinaryMessenger.TaskQueueOptions
    ): BinaryMessenger.TaskQueue {
        assertTrue(options.isSerial)
        return object : BinaryMessenger.TaskQueue {}
    }

    override fun send(channel: String, message: ByteBuffer?) = Unit

    override fun send(
        channel: String,
        message: ByteBuffer?,
        callback: BinaryMessenger.BinaryReply?
    ) = Unit
}
