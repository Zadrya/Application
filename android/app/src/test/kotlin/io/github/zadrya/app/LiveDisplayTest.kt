// SPDX-License-Identifier: GPL-3.0-or-later

package io.github.zadrya.app

import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.github.zadrya.app.SurfaceContent.NothingToShow
import java.io.File
import java.nio.file.Files
import java.util.concurrent.CompletableFuture
import java.util.concurrent.TimeUnit
import org.testng.Assert.assertEquals
import org.testng.Assert.assertFalse
import org.testng.Assert.assertNotEquals
import org.testng.Assert.assertNull
import org.testng.Assert.assertTrue
import org.testng.annotations.AfterMethod
import org.testng.annotations.BeforeMethod
import org.testng.annotations.Test

/** The notifications of the system: what was asked is done [delay] looks later. */
private class FakeScreen : LiveDisplayScreen {
    var allowed = true
    var display: PostedDisplay? = null
    var content: SurfaceContent.Active? = null
    var bootAndVersion = "1 1"
    var delay = 0
    var drops = false
    var throws = false
    val calls = mutableListOf<String>()
    private var coming: (() -> Unit)? = null
    private var looks = 0

    override fun isAllowed() = allowed

    override fun posted(): PostedDisplay? {
        check(!throws)
        if (looks++ >= delay) {
            coming?.invoke()
            coming = null
        }
        return display
    }

    private fun comes(change: () -> Unit) {
        if (drops) return
        looks = 0
        coming = change
    }

    override fun show(content: SurfaceContent.Active, display: PostedDisplay) {
        calls += "show"
        comes {
            this.content = content
            this.display = display
        }
    }

    override fun cancel() {
        calls += "cancel"
        comes(::gone)
    }

    /** Swiped away, at its end, or with a restart: Android removes it. */
    fun gone() {
        display = null
        content = null
    }

    override fun life() = bootAndVersion
}

/** What Android itself does is not covered: see [AndroidLiveDisplay]. */
class LiveDisplayTest {
    private lateinit var base: File
    private lateinit var screen: FakeScreen
    private lateinit var live: LiveDisplay
    private var now = 150L
    private var pauses = 0

    private val named = SurfaceContent.Active(100, 200, NamedSurface("Caffeine", false, null))
    private val hidden = SurfaceContent.Active(100, 200, null)

    @BeforeMethod
    fun create() {
        base = Files.createTempDirectory("live-display").toFile()
        screen = FakeScreen()
        now = 150
        pauses = 0
        live = process()
    }

    @AfterMethod
    fun delete() {
        base.deleteRecursively()
    }

    private fun process() = LiveDisplay(base, screen, { now }) { pauses++ }

    private val file get() = File(base, "live-display")

    @Test
    fun `starts one, changes it, and ends it with nothing left`() {
        assertEquals(live.look(), "nothing")
        assertEquals(live.start(named), "done")
        assertEquals(live.look(), "onShow")
        val first = screen.display!!
        assertEquals(live.update(hidden), "done")
        assertEquals(screen.content, hidden)
        assertEquals(screen.display!!.start, first.start)
        assertNotEquals(screen.display!!.version, first.version)

        assertEquals(live.start(named), "done")
        assertNotEquals(screen.display!!.start, first.start)
        assertEquals(live.end(), "done")
        assertNull(screen.display)
        assertEquals(base.list()!!.toList(), emptyList<String>())
        assertEquals(live.look(), "nothing")
        assertEquals(live.end(), "done")
    }

    @Test
    fun `an answer waits until the system has done it`() {
        screen.delay = 5
        assertEquals(live.start(named), "done")
        assertEquals(screen.content, named)
        assertTrue(pauses > 0)
        assertEquals(live.update(hidden), "done")
        assertEquals(screen.content, hidden)
        assertEquals(live.end(), "done")
        assertNull(screen.content)
    }

    @Test
    fun `what the system drops is a failure, and not for ever`() {
        live.start(named)
        screen.drops = true
        assertEquals(live.update(hidden), "failed")
        assertEquals(pauses, LiveDisplay.TRIES)
        assertEquals(live.start(hidden), "failed")
        assertEquals(live.end(), "failed")
        assertTrue(file.exists())
        screen.drops = false
        // The one that stayed is still known by its start.
        live.removed(screen.display!!.start, byUser = true)
        screen.gone()
        assertEquals(live.look(), "endedByUser")
    }

    @Test
    fun `a first start that fails leaves no reason behind`() {
        screen.drops = true
        assertEquals(live.start(named), "failed")
        assertFalse(file.exists())
    }

    @Test
    fun `only the button is certain to be the user`() {
        live.start(named)
        live.removed(screen.display!!.start, byUser = true)
        assertNull(process().run { screen.posted() })
        assertEquals(process().look(), "endedByUser")
        // The system tells of the removal as well, or the phone restarts.
        screen.bootAndVersion = "2 1"
        assertEquals(process().look(), "endedByUser")
        // Until the next start or end.
        assertEquals(live.end(), "done")
        assertEquals(live.look(), "nothing")
    }

    @Test
    fun `one that was swiped away or timed out is gone without a reason`() {
        live.start(named)
        val start = screen.display!!.start
        screen.gone()
        assertEquals(live.look(), "nothing")
        live.removed(start, byUser = false)
        assertEquals(live.look(), "nothing")
        // Not taken for one that the restart ended.
        screen.bootAndVersion = "2 1"
        assertEquals(live.look(), "nothing")
        assertEquals(live.start(named), "done")
        assertEquals(live.look(), "onShow")
    }

    @Test
    fun `a restart of the phone and an update of the app are the system`() {
        for (life in listOf("2 1", "2 2")) {
            live.start(named)
            screen.gone()
            screen.bootAndVersion = life
            assertEquals(process().look(), "endedBySystem")
        }
        live.start(named)
        assertEquals(live.look(), "onShow")
    }

    @Test
    fun `one that a change brought back after it was swiped away goes`() {
        live.start(named)
        val start = screen.display!!.start
        live.update(hidden)
        live.removed(start, byUser = false)
        screen.posted()
        assertNull(screen.display)
        assertEquals(live.look(), "nothing")
        assertEquals(live.update(hidden), "gone")
    }

    @Test
    fun `word of an earlier one does not touch the one on show`() {
        live.start(named)
        val start = screen.display!!.start
        live.start(named)
        live.removed(start, byUser = true)
        assertEquals(live.look(), "onShow")
        screen.gone()
        assertEquals(live.look(), "nothing")
        assertEquals(live.end(), "done")
        live.removed(start, byUser = true)
        assertFalse(file.exists())
    }

    @Test
    fun `the button counts without a file, and swiping after it changes nothing`() {
        live.start(named)
        file.delete()
        val start = screen.display!!.start
        live.removed(start, byUser = true)
        live.removed(start, byUser = false)
        assertEquals(live.look(), "endedByUser")
    }

    @Test
    fun `without the permission nothing is shown, and what is there is told first`() {
        screen.allowed = false
        assertEquals(live.look(), "notAllowed")
        assertEquals(live.start(named), "notAllowed")
        assertEquals(live.update(named), "notAllowed")
        assertEquals(screen.calls, emptyList<String>())
        screen.allowed = true
        assertEquals(live.update(named), "gone")
        live.start(named)
        screen.allowed = false
        assertEquals(live.look(), "onShow")
        live.end()
    }

    @Test
    fun `nothing is shown outside its time`() {
        for (time in listOf(99L, 200L)) {
            now = time
            assertEquals(live.start(named), "refused")
        }
        assertEquals(live.start(NothingToShow), "refused")
        assertEquals(screen.calls, emptyList<String>())
        now = 150
        live.start(named)
        now = 200
        assertEquals(live.update(named), "gone")
        assertNull(screen.display)
    }

    @Test
    fun `while a wipe is pending nothing is drawn or written, and it ends`() {
        live.start(named)
        val start = screen.display!!.start
        val marker = File(base, "database/wipe-pending")
        marker.parentFile!!.mkdirs()
        marker.writeText("pending")
        screen.calls.clear()
        assertEquals(live.start(named), "refused")
        assertEquals(live.update(hidden), "refused")
        assertEquals(screen.calls, emptyList<String>())
        file.delete()
        live.removed(start, byUser = true)
        assertFalse(file.exists())
        screen.posted()
        assertNull(screen.display)
        assertEquals(process().end(), "done")
    }

    @Test
    fun `the file has nothing of the content`() {
        live.start(named)
        val start = screen.display!!.start
        assertEquals(file.readText(), "SHOWN\n$start\n1 1")
        file.writeText("a file\nof something else")
        screen.gone()
        assertEquals(live.look(), "nothing")
        // Nor does one that cannot be written keep it from being shown.
        file.delete()
        File(file, "a").mkdirs()
        assertEquals(live.start(named), "done")
    }

    private fun ask(method: String, bytes: Any? = null): Any? {
        val answer = CompletableFuture<Any?>()
        LiveDisplayHandler(answers = Runnable::run) { live }.onMethodCall(
            MethodCall(method, bytes),
            object : MethodChannel.Result {
                override fun success(result: Any?) {
                    answer.complete(result)
                }

                override fun error(code: String, message: String?, details: Any?) {
                    answer.complete("error")
                }

                override fun notImplemented() {
                    answer.complete("not implemented")
                }
            }
        )
        return answer.get(10, TimeUnit.SECONDS)
    }

    @Test
    fun `the channel answers names, also when the system throws`() {
        val bytes =
            """{"version":1,"state":"active","lastTakenAt":100,"showUntil":200}""".toByteArray()
        assertEquals(ask("start", bytes), "done")
        assertEquals(screen.content, hidden)
        assertEquals(ask("update", bytes), "done")
        assertEquals(ask("look"), "onShow")
        assertEquals(ask("end"), "done")
        assertEquals(ask("start"), "not implemented")
        assertEquals(ask("start", "x".toByteArray()), "refused")
        screen.throws = true
        assertEquals(ask("look"), "unknown")
        for (method in listOf("start", "update", "end")) {
            assertEquals(ask(method, bytes), "failed", method)
        }
    }
}

/** What fits in the opened notification. */
class LiveDisplayRoomTest {
    private fun content(isApproximate: Boolean) = SurfaceContent.Active(
        0,
        10,
        NamedSurface(
            "Caffeine",
            true,
            SurfaceCurve(0, List(SurfaceCurve.POINT_COUNT) { 100 }, emptyList(), isApproximate)
        )
    )

    @Test
    fun `the curve is shown on a common phone, an estimate only with its words`() {
        for (width in listOf(360, 411, 600)) {
            val plan = LiveDisplayRoom.planFor(content(isApproximate = true), width, 1f)!!
            assertTrue(plan.showsLabels)
            assertTrue(WidgetNote.ESTIMATE in plan.notes)
            assertTrue(LiveDisplayRoom.planFor(content(isApproximate = false), width, 1f) != null)
        }
    }

    @Test
    fun `without room for all of it there is only text`() {
        assertNull(LiveDisplayRoom.planFor(content(isApproximate = true), 320, 1f))
        assertNull(LiveDisplayRoom.planFor(content(isApproximate = false), 360, 2f))
        assertNull(LiveDisplayRoom.planFor(content(isApproximate = false), 0, 1f))
        val hidden = SurfaceContent.Active(0, 10, null)
        assertNull(LiveDisplayRoom.planFor(hidden, 411, 1f))
    }
}
