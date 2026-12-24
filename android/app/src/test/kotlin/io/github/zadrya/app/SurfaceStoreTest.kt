// SPDX-License-Identifier: GPL-3.0-or-later

package io.github.zadrya.app

import android.appwidget.AppWidgetProvider
import android.content.ContextWrapper
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.github.zadrya.app.SurfaceContent.NothingToShow
import java.io.File
import java.io.IOException
import java.nio.file.Files
import java.nio.file.Path
import java.util.concurrent.CompletableFuture
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import java.util.concurrent.TimeoutException
import org.testng.Assert.assertEquals
import org.testng.Assert.assertFalse
import org.testng.Assert.assertNull
import org.testng.Assert.assertThrows
import org.testng.Assert.assertTrue
import org.testng.annotations.AfterMethod
import org.testng.annotations.BeforeMethod
import org.testng.annotations.Test

private class FirstWidget : AppWidgetProvider()

private class SecondWidget : AppWidgetProvider()

/** The home screen, and all it was asked for. [fails] says which calls do. */
private class FakeHome(private val files: () -> List<String> = { emptyList() }) : HomeScreen {
    var ids = mapOf<Class<*>, IntArray>(FirstWidget::class.java to intArrayOf(1))
    var fails: (String) -> Boolean = { false }

    /** What each widget shows. */
    val shown = mutableMapOf<Int, SurfaceContent>()
    val calls = mutableListOf<String>()

    /** The files that were there at each drawing that the system took. */
    val drawnWith = mutableListOf<List<String>>()
    var next: Long? = null

    private fun called(call: String) {
        calls += call
        check(!fails(call))
    }

    override fun placed(provider: Class<out AppWidgetProvider>): IntArray {
        called("placed ${provider.simpleName}")
        return ids[provider] ?: intArrayOf()
    }

    override fun draw(id: Int, content: SurfaceContent) {
        called(if (content is SurfaceContent.Active) "draw $id" else "clear $id")
        shown[id] = content
        drawnWith += files()
    }

    override fun drawAgainAt(instant: Long?) {
        called("again $instant")
        next = instant
    }
}

/** What Android itself does is not covered: see [AndroidHomeScreen]. */
class SurfaceStoreTest {
    private lateinit var base: File
    private lateinit var home: FakeHome
    private lateinit var widgets: SurfaceWidgets

    private val content = SurfaceContent.Active(100, 200, null)

    /** The bytes of [content]. */
    private val bytes =
        """{"version":1,"state":"active","lastTakenAt":100,"showUntil":200}""".toByteArray()

    @BeforeMethod
    fun setUp() {
        base = Files.createTempDirectory("zadrya_surfaces_").toFile()
        home = FakeHome(::files)
        widgets = SurfaceWidgets(listOf(FirstWidget::class.java), home) { 150 }
    }

    @AfterMethod
    fun tearDown() {
        base.deleteRecursively()
    }

    private fun files() = base.walk().filter { it != base }.map { it.toRelativeString(base) }
        .sorted().toList()

    /** The real disk, after what a test does first, which can fail. */
    private fun disk(
        list: (Path) -> Unit = {},
        delete: (Path) -> Unit = {},
        sync: (Path) -> Unit = {},
        exists: (Path) -> Unit = {}
    ) = object : SurfaceDisk() {
        override fun exists(path: Path) = exists(path).let { super.exists(path) }

        override fun list(directory: Path) = list(directory).let { super.list(directory) }

        override fun delete(path: Path) = delete(path).let { super.delete(path) }

        override fun sync(path: Path) = sync(path).let { super.sync(path) }
    }

    /** The code of the error of [action], or null. */
    private fun failure(action: () -> Unit): String? = try {
        action()
        null
    } catch (error: SurfaceStoreException) {
        error.code
    }

    @Test
    fun `writes one file, replaces it, and draws it after`() {
        val store = SurfaceStore(base, widgets)
        val written = listOf("surfaces", "surfaces/content.json")
        store.write("something longer that nobody can read, and no widget shows".toByteArray())
        assertEquals(home.shown, mapOf(1 to NothingToShow))
        store.write(bytes)
        assertEquals(files(), written)
        assertEquals(File(base, "surfaces/content.json").readBytes(), bytes)
        assertEquals(home.shown, mapOf(1 to content))
        assertEquals(home.drawnWith, listOf(written, written))
        assertEquals(home.next, 200L)
    }

    @Test
    fun `replaces what a killed app left half written`() {
        File(base, "surfaces").mkdir()
        File(base, "surfaces/content.json.new").writeText("the rest of an older content")
        SurfaceStore(base, widgets).write("new".toByteArray())
        assertEquals(files(), listOf("surfaces", "surfaces/content.json"))
        assertEquals(File(base, "surfaces/content.json").readText(), "new")
    }

    @Test
    fun `a write that fails leaves nothing, not even the content before`() {
        // Each cannot be written, or not replaced.
        for (obstacle in listOf("surfaces/content.json.new/a", "surfaces/content.json/a")) {
            home.shown[1] = content
            File(base, obstacle).mkdirs()
            File(base, "surfaces/content.json").takeIf { !it.exists() }?.writeText("Caffeine")
            val store = SurfaceStore(base, widgets)
            assertEquals(failure { store.write("new".toByteArray()) }, "writeFailed", obstacle)
            assertEquals(files(), emptyList<String>(), obstacle)
            assertEquals(home.shown, mapOf(1 to NothingToShow), obstacle)
        }
    }

    @Test
    fun `a write that fails and cannot delete the content before says so`() {
        File(base, "surfaces/content.json/a").mkdirs()
        val store = SurfaceStore(base, widgets, disk(delete = { throw IOException() }))
        assertEquals(failure { store.write("new".toByteArray()) }, "deleteFailed")
        assertEquals(home.shown, mapOf(1 to NothingToShow))
    }

    @Test
    fun `deletes the directory with all in it, and nothing else`() {
        File(base, "database").mkdir()
        File(base, "surfaces/a/b").mkdirs()
        File(base, "surfaces/content.json").writeText("Caffeine")
        Files.createSymbolicLink(
            File(base, "surfaces/link").toPath(),
            File(base, "database").toPath()
        )
        File(base, "database/zadrya.db").writeText("x")
        SurfaceStore(base, widgets).delete()
        assertEquals(files(), listOf("database", "database/zadrya.db"))
    }

    /** An app killed in between leaves nothing on the home screen. */
    @Test
    fun `a delete takes the content off the widgets before the file goes`() {
        val store = SurfaceStore(base, widgets)
        store.write(bytes)
        store.delete()
        assertEquals(home.calls.takeLast(3), listOf("placed FirstWidget", "again null", "clear 1"))
        assertTrue("surfaces/content.json" in home.drawnWith.last())
        assertEquals(files(), emptyList<String>())
        // A wipe that was killed before it drew them finds no file.
        home.shown[1] = content
        store.delete()
        assertEquals(home.shown, mapOf(1 to NothingToShow))
    }

    @Test
    fun `a widget that cannot be cleared is told, once the file is gone`() {
        val store = SurfaceStore(base, widgets)
        for (failing in listOf("clear 1", "placed FirstWidget")) {
            home.fails = { false }
            store.write(bytes)
            home.fails = { it == failing }
            assertEquals(failure { store.delete() }, "notDrawn", failing)
            assertEquals(files(), emptyList<String>())
            assertEquals(home.shown, mapOf(1 to content))
        }
        // The second try is enough.
        var left = 2
        home.fails = { it == "clear 1" && left-- > 0 }
        assertNull(failure { store.delete() })
        assertEquals(home.shown, mapOf(1 to NothingToShow))
        // A file that may be left says more than a drawing.
        home.fails = { it == "clear 1" }
        File(base, "surfaces").mkdir()
        val stuck = SurfaceStore(base, widgets, disk(delete = { throw IOException() }))
        assertEquals(failure { stuck.delete() }, "deleteFailed")
    }

    /** Its content may be older than the switch that hides names. */
    @Test
    fun `a write that no widget shows is told, and keeps the file`() {
        home.fails = { it == "draw 1" || it == "clear 1" }
        assertEquals(failure { SurfaceStore(base, widgets).write(bytes) }, "notDrawn")
        assertEquals(files(), listOf("surfaces", "surfaces/content.json"))
        // One that failed is that first.
        File(base, "surfaces/content.json.new").mkdirs()
        assertEquals(failure { SurfaceStore(base, widgets).write(bytes) }, "writeFailed")
    }

    @Test
    fun `an entry that cannot be deleted keeps no other, and is a failure`() {
        File(base, "surfaces").mkdir()
        val names = listOf("content.json", "content.json.new")
        for (stuck in names) {
            names.forEach { File(base, "surfaces/$it").writeText("Caffeine") }
            val store = SurfaceStore(
                base,
                widgets,
                disk(delete = { if (it.endsWith(stuck)) throw IOException() })
            )
            assertEquals(failure { store.delete() }, "deleteFailed")
            assertEquals(files(), listOf("surfaces", "surfaces/$stuck"))
        }
    }

    @Test
    fun `the files are deleted although the directory cannot be listed`() {
        File(base, "surfaces").mkdir()
        listOf("content.json", "content.json.new").forEach {
            File(base, "surfaces/$it").writeText("Caffeine")
        }
        val store = SurfaceStore(base, widgets, disk(list = { throw IOException() }))
        assertEquals(failure { store.delete() }, "deleteFailed")
        assertEquals(files(), listOf("surfaces"))
    }

    /** What a power loss leaves is never empty, nor the content before. */
    @Test
    fun `the new file is on the disk before the rename, and the rename after it`() {
        val synced = mutableListOf<String>()
        val watched = disk(
            sync = {
                val current = File(base, "surfaces/content.json").takeIf(File::exists)?.readText()
                synced += "${it.fileName}: $current"
            }
        )
        val store = SurfaceStore(base, widgets, watched)
        store.write("old".toByteArray())
        store.write("new".toByteArray())
        assertEquals(
            synced,
            listOf(
                "content.json.new: null",
                "surfaces: old",
                "content.json.new: old",
                "surfaces: new"
            )
        )
    }

    @Test
    fun `syncs the directory once the file is deleted, and needs no answer`() {
        val synced = mutableListOf<String>()
        val watched = disk(sync = { synced += "${it.fileName}: ${files()}" })
        SurfaceStore(base, widgets).write("old".toByteArray())
        SurfaceStore(base, widgets, watched).delete()
        assertEquals(synced, listOf("surfaces: [surfaces]"))

        SurfaceStore(base, widgets).write("old".toByteArray())
        val refusing = SurfaceStore(base, widgets, disk(sync = { throw IOException() }))
        assertEquals(failure { refusing.delete() }, null)
        assertEquals(files(), emptyList<String>())
    }

    @Test
    fun `only a file that cannot be synced is a failed write`() {
        fun failing(name: String) =
            SurfaceStore(base, widgets, disk(sync = { if (it.endsWith(name)) throw IOException() }))
        failing("surfaces").write("new".toByteArray())
        assertEquals(File(base, "surfaces/content.json").readText(), "new")
        assertEquals(
            failure { failing("content.json.new").write("newer".toByteArray()) },
            "writeFailed"
        )
        assertEquals(files(), emptyList<String>())
    }

    @Test
    fun `a widget is installed when one of any provider is placed`() {
        val both = listOf(FirstWidget::class.java, SecondWidget::class.java)
        assertEquals(SurfaceWidgets(emptyList(), home).presence(), "none")
        val two = SurfaceWidgets(both, home)
        for (placed in both) {
            home.ids = mapOf(placed to intArrayOf(7))
            assertEquals(two.presence(), "installed")
        }
        home.ids = emptyMap()
        assertEquals(two.presence(), "none")
        home.fails = { it.startsWith("placed") }
        assertEquals(two.presence(), "unknown")
    }

    @Test
    fun `a disk that does not say whether there is a file is no answer`() {
        assertEquals(SurfaceStore(base, widgets).hasFile(), false)
        val refusing = disk(exists = { throw IOException() })
        assertNull(SurfaceStore(base, widgets, refusing).hasFile())
    }

    /** A wipe that was killed after it cleared the widgets left the file. */
    @Test
    fun `nothing is drawn from the file while a wipe is pending`() {
        val store = SurfaceStore(base, widgets)
        val marker = File(base, "database/wipe-pending")
        marker.parentFile!!.mkdirs()
        store.write(bytes)
        for ((said, shown) in listOf(
            "pending" to NothingToShow,
            "retired" to content,
            "pend" to content,
            "" to content
        )) {
            marker.writeText(said)
            assertTrue(store.draw())
            assertEquals(home.shown, mapOf(1 to shown), said)
        }
        // One that cannot be read says nothing about the journal.
        marker.delete()
        marker.mkdirs()
        assertTrue(store.draw())
        assertEquals(home.shown, mapOf(1 to NothingToShow))
        assertNull(home.next)
        marker.delete()
        assertTrue(store.draw())
        assertEquals(home.shown, mapOf(1 to content))
    }

    @Test
    fun `every placed widget is drawn, whatever another does`() {
        val providers = listOf(FirstWidget::class.java, SecondWidget::class.java)
        home.ids = mapOf(providers[0] to intArrayOf(1, 2), providers[1] to intArrayOf(3))
        val widgets = SurfaceWidgets(providers, home) { 150 }
        assertTrue(widgets.show(content))
        assertEquals(home.shown, mapOf(1 to content, 2 to content, 3 to content))
        // One that cannot be drawn shows nothing, rather than what is older.
        home.fails = { it == "draw 1" }
        assertTrue(widgets.show(content))
        assertEquals(home.shown, mapOf(1 to NothingToShow, 2 to content, 3 to content))
        home.fails = { it == "clear 1" || it == "placed SecondWidget" }
        assertFalse(widgets.show(NothingToShow))
        assertEquals(home.shown[2], NothingToShow)
    }

    @Test
    fun `a widget is drawn again when its content begins and ends`() {
        fun showAt(now: Long) = SurfaceWidgets(listOf(FirstWidget::class.java), home) { now }
            .show(content).let { home.next to home.shown[1] }
        // The clock was set back.
        assertEquals(showAt(99), 100L to NothingToShow)
        assertEquals(showAt(100), 200L to content)
        assertEquals(showAt(200), null to NothingToShow)
        // Without a widget nothing wakes the app.
        home.ids = emptyMap()
        assertEquals(showAt(150).first, null)
    }

    @Test
    fun `a content that nothing would take away is not drawn`() {
        home.fails = { it == "again 200" }
        assertTrue(widgets.show(content))
        assertEquals(home.shown, mapOf(1 to NothingToShow))
    }

    @Test
    fun `the widget of the app shows the content`() {
        assertEquals(SurfaceWidgets.PROVIDERS, listOf(ExperienceWidgetProvider::class.java))
        assertEquals(SurfaceWidgets.ofApp(ContextWrapper(null)).presence(), "none")
    }

    /** Asks as an engine of its own does, and gives the answer to come. */
    private fun ask(method: String, bytes: Any? = null, storage: () -> File = { base }) =
        RecordingAnswer().also {
            SurfaceStoreHandler(widgets, answers = Runnable::run, base = storage)
                .onMethodCall(MethodCall(method, bytes), it)
        }.answer

    private fun call(method: String, bytes: Any? = null, storage: () -> File = { base }) =
        ask(method, bytes, storage).get(10, TimeUnit.SECONDS)

    /** Android can end an activity, and its engine, while a call is under way. */
    @Test
    fun `a write that stalls in an old engine ends before the delete of a new one`() {
        val resumed = CountDownLatch(1)
        val written = ask("write", "Caffeine".toByteArray()) { resumed.await().let { base } }
        val deleted = ask("delete")
        assertThrows(TimeoutException::class.java) { deleted.get(300, TimeUnit.MILLISECONDS) }
        resumed.countDown()
        assertEquals(deleted.get(10, TimeUnit.SECONDS), true)
        assertTrue(written.isDone)
        assertEquals(files(), emptyList<String>())
    }

    @Test
    fun `an answer goes back where the caller wants it`() {
        val waiting = mutableListOf<Runnable>()
        val ran = CountDownLatch(1)
        val result = RecordingAnswer()
        SurfaceStoreHandler(widgets, answers = {
            waiting += it
            ran.countDown()
        }) { base }
            .onMethodCall(MethodCall("delete", null), result)
        ran.await(10, TimeUnit.SECONDS)
        assertFalse(result.answer.isDone)
        waiting.single().run()
        assertEquals(result.answer.get(), true)
    }

    @Test
    fun `the channel answers true, the presence, or only a code`() {
        assertEquals(call("write", "x".toByteArray()), true)
        assertTrue(File(base, "surfaces/content.json").exists())
        assertEquals(call("widgets"), mapOf("presence" to "installed", "hasFile" to true))
        assertEquals(call("delete"), true)
        assertEquals(call("widgets"), mapOf("presence" to "installed", "hasFile" to false))
        assertEquals(
            call("widgets") { throw IllegalStateException("Caffeine") },
            mapOf("presence" to "installed", "hasFile" to null)
        )
        assertFalse(File(base, "surfaces").exists())

        File(base, "surfaces/content.json/a").mkdirs()
        assertEquals(call("write", "x".toByteArray()), "error writeFailed, null, null")
        assertEquals(
            call("delete") { throw IllegalStateException("Caffeine") },
            "error unavailable, null, null"
        )
        for (answer in listOf(call("write"), call("write", "text"), call("protect"))) {
            assertEquals(answer, "not implemented")
        }
        assertEquals(files(), emptyList<String>())
    }
}

private class RecordingAnswer : MethodChannel.Result {
    val answer = CompletableFuture<Any?>()

    override fun success(result: Any?) {
        answer.complete(result)
    }

    override fun error(code: String, message: String?, details: Any?) {
        answer.complete("error $code, $message, $details")
    }

    override fun notImplemented() {
        answer.complete("not implemented")
    }
}
