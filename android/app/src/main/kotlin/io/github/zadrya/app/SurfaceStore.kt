// SPDX-License-Identifier: GPL-3.0-or-later

package io.github.zadrya.app

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.IOException
import java.io.UncheckedIOException
import java.nio.file.Files
import java.nio.file.NoSuchFileException
import java.nio.file.Path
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
    private val deleteEntry: (Path) -> Unit = { Files.deleteIfExists(it) }
) {
    private val target = SurfaceFile(base)

    /**
     * Replaces the file. A failure leaves none, neither the new content nor the
     * one before it, which may have a name that is hidden by now; only
     * `deleteFailed` says that something may be left.
     */
    fun write(bytes: ByteArray) {
        try {
            // Always the same name, so one that a killed app left is replaced,
            // and never a second copy.
            val new = File(target.directory, "${target.file.name}.new")
            target.directory.mkdirs()
            new.writeBytes(bytes)
            if (!new.renameTo(target.file)) throw IOException()
        } catch (_: IOException) {
            delete()
            throw SurfaceStoreException("writeFailed")
        }
        widgets.redraw()
    }

    /**
     * Deletes the directory with everything in it. The widgets are always drawn
     * again, and after it: a wipe that was killed once the file was gone may not
     * have asked for it.
     */
    fun delete() {
        try {
            if (!deleteDirectory()) throw SurfaceStoreException("deleteFailed")
        } finally {
            widgets.redraw()
        }
    }

    /** Whether nothing is left. Every entry is tried; a link is not followed. */
    private fun deleteDirectory(): Boolean {
        // Each directory comes before what it holds.
        val entries = try {
            Files.walk(target.directory.toPath()).use { it.iterator().asSequence().toList() }
        } catch (_: NoSuchFileException) {
            return true
        } catch (_: IOException) {
            return false
        } catch (_: UncheckedIOException) {
            return false
        }
        return entries.asReversed().map { runCatching { deleteEntry(it) }.isSuccess }.all { it }
    }
}

/**
 * The widgets that show the content of the file: those of [providers]. [placed]
 * gives the ids of the widgets of one that are on a screen, and [update] asks it
 * to draw them.
 */
class SurfaceWidgets(
    private val providers: List<Class<out AppWidgetProvider>>,
    private val placed: (Class<out AppWidgetProvider>) -> IntArray,
    private val update: (Class<out AppWidgetProvider>, IntArray) -> Unit
) {
    /**
     * Whether there is one, as a `WidgetPresence` name of the Dart side. An
     * error is no answer: it must not read as "none".
     */
    fun presence(): String = try {
        if (providers.any { placed(it).isNotEmpty() }) "installed" else "none"
    } catch (_: RuntimeException) {
        "unknown"
    }

    /**
     * Asks for a new drawing of every one: the home screen keeps the last until
     * then. An error stops neither the others nor the caller, who may be in the
     * middle of a wipe.
     */
    fun redraw() {
        for (provider in providers) {
            runCatching {
                val ids = placed(provider)
                if (ids.isNotEmpty()) update(provider, ids)
            }
        }
    }

    companion object {
        /**
         * Every provider that draws the content of [SurfaceFile]. None does yet:
         * [ExperienceWidgetProvider] is a placeholder that reads nothing, so it
         * is no reason to write the file.
         */
        internal val PROVIDERS = emptyList<Class<out AppWidgetProvider>>()

        fun ofApp(context: Context) = SurfaceWidgets(
            PROVIDERS,
            placed = { provider ->
                // Null on a device without widgets.
                context.getSystemService(AppWidgetManager::class.java)
                    ?.getAppWidgetIds(ComponentName(context, provider)) ?: intArrayOf()
            },
            // The system delivers it even if the app is killed right after.
            update = { provider, ids ->
                context.sendBroadcast(
                    Intent(context, provider)
                        .setAction(AppWidgetManager.ACTION_APPWIDGET_UPDATE)
                        .putExtra(AppWidgetManager.EXTRA_APPWIDGET_IDS, ids)
                        .addFlags(Intent.FLAG_RECEIVER_FOREGROUND)
                )
            }
        )
    }
}

/**
 * The method channel of `SurfaceStore` in Dart:
 * - `write`, with the bytes of the file, and `delete`: each answers `true`, or
 *   an error whose code is that of a [SurfaceStoreException];
 * - `widgets`: answers a `WidgetPresence` name of the Dart side.
 *
 * It has no `protect`: the manifest keeps the whole app out of backups.
 *
 * The calls of every engine of the process run in [QUEUE], so also with a second
 * engine no write ends after a delete that was asked for later, and no two write
 * the same file. [answers] gives them back, on the main thread.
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
                call.method == "widgets" -> widgets.presence().let { name -> { it.success(name) } }
                call.method == "write" && bytes is ByteArray -> done { it.write(bytes) }
                call.method == "delete" -> done { it.delete() }
                else -> { it -> it.notImplemented() }
            }
            answers.execute { answer(result) }
        }
    }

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
        private val QUEUE = Executors.newSingleThreadExecutor { Thread(it, "surfaces") }
    }
}
