// SPDX-License-Identifier: GPL-3.0-or-later

package io.github.zadrya.app

import java.io.File
import java.io.IOException
import java.nio.file.Files
import org.testng.Assert.assertEquals
import org.testng.Assert.assertFalse
import org.testng.Assert.assertThrows
import org.testng.Assert.assertTrue
import org.testng.annotations.AfterMethod
import org.testng.annotations.BeforeMethod
import org.testng.annotations.Test

/** When a channel is cleared (docs/adr/0055-notification-delivery.md). */
class NotificationHistoryTest {
    private lateinit var base: File
    private val cleared = mutableListOf<Pair<String, Boolean>>()
    private var throws = false

    /** What a new process has. */
    private val history
        get() = NotificationHistory(
            base,
            object : NotificationChannels {
                override fun clear(channel: String, isKept: Boolean) {
                    check(!throws)
                    cleared += channel to isKept
                }
            }
        )

    @BeforeMethod
    fun setUp() {
        base = Files.createTempDirectory("history").toFile()
        cleared.clear()
        throws = false
    }

    @AfterMethod
    fun tearDown() {
        base.deleteRecursively()
    }

    @Test
    fun `names that were hidden are removed once, and the channel stays`() {
        history.willName("a")
        history.willName("a")
        history.willName("b")
        assertEquals(cleared, emptyList<Pair<String, Boolean>>())
        history.namesHidden("a")
        history.namesHidden("a")
        assertEquals(cleared, listOf("a" to true))
        history.willName("a")
        history.namesHidden("a")
        assertEquals(cleared, listOf("a" to true, "a" to true))
    }

    @Test
    fun `a channel that never had a name is left alone`() {
        history.namesHidden("a")
        assertEquals(cleared, emptyList<Pair<String, Boolean>>())
    }

    @Test
    fun `with one on show it waits for the end, unless a name comes again`() {
        history.namesHiddenOnShow("a")
        history.ended("a")
        history.willName("a")
        history.ended("a")
        history.namesHiddenOnShow("a")
        history.willName("a")
        history.ended("a")
        assertEquals(cleared, emptyList<Pair<String, Boolean>>())
        history.namesHiddenOnShow("a")
        history.ended("a")
        history.ended("a")
        assertEquals(cleared, listOf("a" to true))
    }

    @Test
    fun `what did not work is done again`() {
        history.willName("a")
        throws = true
        assertThrows(IllegalStateException::class.java) { history.namesHidden("a") }
        throws = false
        history.namesHidden("a")
        assertEquals(cleared, listOf("a" to true))
    }

    @Test
    fun `a wipe goes on when the system keeps the channel of the reminders`() {
        history.willName("reminders")
        throws = true
        history.wiped("reminders")
        assertFalse(File(base, "named-channels/reminders").exists())
    }

    @Test
    fun `a wipe clears for good, known or not`() {
        history.wiped("a")
        history.willName("a")
        history.wiped("a")
        assertEquals(cleared, listOf("a" to false, "a" to false))
        history.namesHidden("a")
        assertEquals(cleared.size, 2)
    }

    @Test
    fun `the note holds nothing, and one that cannot be written is an error`() {
        history.willName("a")
        val note = File(base, "named-channels/a")
        assertTrue(note.exists())
        assertEquals(note.length(), 0L)
        history.namesHidden("a")
        assertFalse(note.exists())
        File(base, "named-channels").run {
            delete()
            writeText("in the way")
        }
        assertThrows(IOException::class.java) { history.willName("a") }
    }
}
