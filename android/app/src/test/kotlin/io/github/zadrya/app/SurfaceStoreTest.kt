// SPDX-License-Identifier: GPL-3.0-or-later

package io.github.zadrya.app

import android.appwidget.AppWidgetProvider
import android.content.ContextWrapper
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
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

/**
 * What asks Android for the widgets is not covered: android.jar does nothing in
 * unit tests.
 */
class SurfaceStoreTest {
    private lateinit var base: File

    /** The files that were there at each new drawing. */
    private val drawn = mutableListOf<List<String>>()

    private val widgets = SurfaceWidgets(
        listOf(FirstWidget::class.java),
        placed = { intArrayOf(1) },
        update = { _, _ -> drawn += files() }
    )

    @BeforeMethod
    fun setUp() {
        base = Files.createTempDirectory("zadrya_surfaces_").toFile()
        drawn.clear()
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
    fun `writes one file, replaces it, and has the widgets drawn after`() {
        val store = SurfaceStore(base, widgets)
        val written = listOf("surfaces", "surfaces/content.json")
        for (content in listOf("a longer one", "short")) {
            store.write(content.toByteArray())
            assertEquals(files(), written)
            assertEquals(File(base, "surfaces/content.json").readText(), content)
        }
        assertEquals(drawn, listOf(written, written))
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
            drawn.clear()
            File(base, obstacle).mkdirs()
            File(base, "surfaces/content.json").takeIf { !it.exists() }?.writeText("Caffeine")
            val store = SurfaceStore(base, widgets)
            assertEquals(failure { store.write("new".toByteArray()) }, "writeFailed", obstacle)
            assertEquals(files(), emptyList<String>(), obstacle)
            assertEquals(drawn, listOf(emptyList<String>()), obstacle)
        }
    }

    @Test
    fun `a write that fails and cannot delete the content before says so`() {
        File(base, "surfaces/content.json/a").mkdirs()
        val store = SurfaceStore(base, widgets, disk(delete = { throw IOException() }))
        assertEquals(failure { store.write("new".toByteArray()) }, "deleteFailed")
        assertEquals(drawn.size, 1)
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
        assertEquals(drawn, listOf(files()))
    }

    /** A wipe killed after the file was gone may not have asked for it. */
    @Test
    fun `deletes nothing twice, and has the widgets drawn each time`() {
        val store = SurfaceStore(base, widgets)
        store.delete()
        store.delete()
        assertEquals(drawn.size, 2)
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
            drawn.clear()
            assertEquals(failure { store.delete() }, "deleteFailed")
            assertEquals(files(), listOf("surfaces", "surfaces/$stuck"))
            assertEquals(drawn.size, 1)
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

        fun presence(providers: List<Class<out AppWidgetProvider>>, ids: (Class<*>) -> IntArray) =
            SurfaceWidgets(providers, ids) { _, _ -> }.presence()

        assertEquals(presence(emptyList()) { intArrayOf(1) }, "none")
        assertEquals(presence(both) { intArrayOf() }, "none")
        for (placed in both) {
            assertEquals(
                presence(both) { if (it == placed) intArrayOf(7) else intArrayOf() },
                "installed"
            )
        }
        assertEquals(presence(both) { throw IllegalStateException() }, "unknown")
    }

    @Test
    fun `every placed widget is drawn, whatever another does`() {
        val asked = mutableListOf<String>()
        val providers =
            listOf(FirstWidget::class.java, SecondWidget::class.java, FirstWidget::class.java)
        SurfaceWidgets(
            providers,
            placed = { if (it == FirstWidget::class.java) intArrayOf(1, 2) else intArrayOf() }
        ) { provider, ids ->
            asked += "${provider.simpleName} ${ids.toList()}"
            throw IllegalStateException()
        }.redraw()
        assertEquals(asked, listOf("FirstWidget [1, 2]", "FirstWidget [1, 2]"))

        SurfaceWidgets(providers, placed = { throw IllegalStateException() }) { _, _ -> }.redraw()
    }

    @Test
    fun `a disk that does not say whether there is a file is no answer`() {
        assertEquals(SurfaceStore(base, widgets).hasFile(), false)
        val refusing = disk(exists = { throw IOException() })
        assertNull(SurfaceStore(base, widgets, refusing).hasFile())
    }

    /**
     * The placeholder is not a reason to write the file. The slice of the real
     * widget changes this (docs/adr/0058-android-widget.md).
     */
    @Test
    fun `no widget of the app shows the content yet`() {
        assertTrue(SurfaceWidgets.PROVIDERS.isEmpty())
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

    /** A new drawing that fails is no reason for a wipe to stop. */
    @Test
    fun `a file is deleted although no widget can be drawn`() {
        File(base, "surfaces/a").mkdirs()
        val broken = SurfaceWidgets(
            listOf(FirstWidget::class.java),
            placed = { throw IllegalStateException() }
        ) { _, _ -> }
        SurfaceStore(base, broken).delete()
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
