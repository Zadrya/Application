// SPDX-License-Identifier: GPL-3.0-or-later

package io.github.zadrya.app

import android.appwidget.AppWidgetProvider
import android.content.Context
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.IOException
import java.io.UncheckedIOException
import java.nio.channels.FileChannel
import java.nio.file.Files
import java.nio.file.NoSuchFileException
import java.nio.file.Path
import java.nio.file.StandardOpenOption
import java.nio.file.attribute.BasicFileAttributes
import java.util.concurrent.Executor
import java.util.concurrent.Executors

/**
 * The file could not be written or deleted. [code] is sent to Dart, and must be
 * a `SurfaceStoreFailure` name in lib/features/surfaces/data/surface_store.dart.
 * It says nothing else: neither the content nor the system's own error.
 */
class SurfaceStoreException(val code: String) : Exception()

/**
 * Writes and deletes the one unencrypted file the widgets read
 * (docs/adr/0058-android-widget.md), in the private storage at [base].
 * [SurfaceFile] says where it is and reads it.
 */
class SurfaceStore(
    base: File,
    private val widgets: SurfaceWidgets,
    private val disk: SurfaceDisk = SurfaceDisk()
) {
    private val target = SurfaceFile(base)
    private val wipe = WipeMarker(base)

    /** Always the same name: what a killed app left is replaced, not kept. */
    private val new = File(target.directory, "${target.file.name}.new")

    /**
     * Replaces the file and draws it. A write that fails leaves none, neither
     * the new content nor the one before it, which may have a name that is
     * hidden by now; only `deleteFailed` says that something may be left. With
     * `notDrawn` the file is written, and a widget may show the content before.
     */
    fun write(bytes: ByteArray) {
        try {
            target.directory.mkdirs()
            new.writeBytes(bytes)
            // Before the rename, or a power loss could leave an empty file.
            disk.sync(new.toPath())
            if (!new.renameTo(target.file)) throw IOException()
            syncDirectory()
        } catch (_: IOException) {
            try {
                delete()
            } catch (error: SurfaceStoreException) {
                if (error.code == "deleteFailed") throw error
            }
            throw SurfaceStoreException("writeFailed")
        }
        if (!draw()) throw SurfaceStoreException("notDrawn")
    }

    /**
     * Takes the content off every widget, and then deletes the directory with
     * everything in it. In this order an app that is killed between them leaves
     * nothing on the home screen. The widgets are always drawn, also when there
     * is no file: an earlier try may have been killed before it drew them.
     *
     * With `notDrawn` nothing is left but what a widget may still show.
     */
    fun delete() {
        val nothing = SurfaceContent.NothingToShow
        val cleared = widgets.show(nothing)
        val deleted = deleteDirectory()
        // A second try for what the first could not draw.
        val drawn = cleared || widgets.show(nothing)
        if (!deleted) throw SurfaceStoreException("deleteFailed")
        if (!drawn) throw SurfaceStoreException("notDrawn")
    }

    /**
     * Draws what the file says now, and answers as [SurfaceWidgets.show]. While
     * a wipe is pending that is nothing: one that was killed after it cleared
     * the widgets may have left the file.
     */
    fun draw(): Boolean =
        widgets.show(if (wipe.mayBePending()) SurfaceContent.NothingToShow else target.read())

    /** Whether there is a file, or null when the disk does not say. */
    fun hasFile(): Boolean? = try {
        disk.exists(target.file.toPath())
    } catch (_: IOException) {
        null
    }

    /**
     * Has a rename or a delete reach the disk, or a power loss could bring the
     * content before back, with a name that is hidden or wiped by now. The file
     * is replaced or gone either way, so a system that refuses is no failure.
     */
    private fun syncDirectory() {
        try {
            disk.sync(target.directory.toPath())
        } catch (_: IOException) {
            // See above.
        }
    }

    /**
     * Whether nothing is left. The two files are tried first, also when the
     * directory cannot be listed, and then every entry of the list. A link
     * inside the directory is not followed.
     */
    private fun deleteDirectory(): Boolean {
        listOf(target.file, new).forEach { runCatching { disk.delete(it.toPath()) } }
        // While the directory is still there.
        syncDirectory()
        val entries = try {
            disk.list(target.directory.toPath())
        } catch (_: NoSuchFileException) {
            return true
        } catch (_: IOException) {
            return false
        } catch (_: UncheckedIOException) {
            return false
        }
        return entries.asReversed().map { runCatching { disk.delete(it) }.isSuccess }.all { it }
    }
}

/** What the store asks of the disk; tests replace it to fail or to watch. */
open class SurfaceDisk {
    /** Whether [path] is there; throws when that cannot be told. */
    open fun exists(path: Path): Boolean = try {
        Files.readAttributes(path, BasicFileAttributes::class.java)
        true
    } catch (_: NoSuchFileException) {
        false
    }

    /** [directory] and all it holds, each directory before what it holds. */
    open fun list(directory: Path): List<Path> =
        Files.walk(directory).use { it.iterator().asSequence().toList() }

    open fun delete(path: Path) {
        Files.deleteIfExists(path)
    }

    /** Returns once what was written to a file or directory is on the disk. */
    open fun sync(path: Path) =
        FileChannel.open(path, StandardOpenOption.READ).use { it.force(true) }
}

/** What the home screen does for [SurfaceWidgets]. Every call can throw. */
interface HomeScreen {
    /** The ids of the widgets of [provider] that are on a screen. */
    fun placed(provider: Class<out AppWidgetProvider>): IntArray

    /** Replaces the drawing of one widget; returns once the system has it. */
    fun draw(id: Int, content: SurfaceContent)

    /**
     * Has the widgets drawn again soon after [instant], also when the app does
     * not run, and never before it. Null for never. It replaces an earlier one.
     */
    fun drawAgainAt(instant: Long?)
}

/** The widgets that show the content of the file: those of [providers]. */
class SurfaceWidgets(
    private val providers: List<Class<out AppWidgetProvider>>,
    private val home: HomeScreen,
    private val now: () -> Long = System::currentTimeMillis
) {
    /**
     * Whether there is one, as a `WidgetPresence` name of the Dart side. An
     * error is no answer: it must not read as "none".
     */
    fun presence(): String = try {
        if (providers.any { home.placed(it).isNotEmpty() }) "installed" else "none"
    } catch (_: RuntimeException) {
        "unknown"
    }

    /**
     * Draws what [content] shows now in every widget, and answers whether the
     * system took a drawing for each. No error is thrown, and one widget that
     * cannot be drawn keeps no other from it: the caller may be in the middle of
     * a wipe.
     */
    fun show(content: SurfaceContent): Boolean {
        val placed = providers.map { runCatching { home.placed(it) } }
        val ids = placed.mapNotNull { it.getOrNull() }.flatMap { it.toList() }
        val now = now()
        val next = if (ids.isEmpty()) null else content.nextChangeAfter(now)
        // What nothing would take away at its end is not drawn at all.
        val canEnd = runCatching { home.drawAgainAt(next) }.isSuccess
        val visible = if (canEnd) content.visibleAt(now) else SurfaceContent.NothingToShow
        val drawn = ids.map { id ->
            runCatching { home.draw(id, visible) }
                .recoverCatching { home.draw(id, SurfaceContent.NothingToShow) }
                .isSuccess
        }
        return placed.all { it.isSuccess } && drawn.all { it }
    }

    companion object {
        /** Every provider that draws the content of [SurfaceFile]. */
        internal val PROVIDERS: List<Class<out AppWidgetProvider>> =
            listOf(ExperienceWidgetProvider::class.java)

        fun ofApp(context: Context) = SurfaceWidgets(PROVIDERS, AndroidHomeScreen(context))
    }
}

/**
 * The method channel of `SurfaceStore` in Dart:
 * - `write`, with the bytes of the file, and `delete`: each answers `true`, or
 *   an error whose code is that of a [SurfaceStoreException];
 * - `widgets`: answers a map with `presence`, a `WidgetPresence` name of the Dart
 *   side, and `hasFile`, null when that is not known. The file goes without Dart
 *   when the last widget is removed ([ExperienceWidgetProvider]).
 *
 * It has no `protect`: the manifest keeps the whole app out of backups.
 *
 * The calls of every engine of the process run in [QUEUE], so also with a second
 * engine no write ends after a delete that was asked for later, and no two write
 * the same file; nor does a widget draw what it read before a delete, since
 * [ExperienceWidgetProvider] uses it too. [answers] gives them back, on the main thread.
 */
class SurfaceStoreHandler(
    private val widgets: SurfaceWidgets,
    private val answers: Executor,
    /** The private storage, which can need the disk. */
    private val base: () -> File
) : MethodChannel.MethodCallHandler {
    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        val bytes = call.arguments
        QUEUE.execute {
            val answer: (MethodChannel.Result) -> Unit = when {
                call.method == "widgets" -> presence().let { answer -> { it.success(answer) } }
                call.method == "write" && bytes is ByteArray -> done { it.write(bytes) }
                call.method == "delete" -> done { it.delete() }
                else -> { it -> it.notImplemented() }
            }
            answers.execute { answer(result) }
        }
    }

    private fun presence() = mapOf(
        "presence" to widgets.presence(),
        "hasFile" to runCatching { SurfaceStore(base(), widgets).hasFile() }.getOrNull()
    )

    private fun done(action: (SurfaceStore) -> Unit): (MethodChannel.Result) -> Unit {
        val failure = try {
            action(SurfaceStore(base(), widgets))
            return { it.success(true) }
        } catch (error: SurfaceStoreException) {
            error
        } catch (_: Exception) {
            SurfaceStoreException("unavailable")
        }
        return { it.error(failure.code, null, null) }
    }

    companion object {
        const val CHANNEL = "io.github.zadrya.app/surfaces"

        /** One for the process, away from the main thread, as it uses the disk. */
        internal val QUEUE = Executors.newSingleThreadExecutor { Thread(it, "surfaces") }
    }
}
