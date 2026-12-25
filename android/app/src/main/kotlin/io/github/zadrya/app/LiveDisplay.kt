// SPDX-License-Identifier: GPL-3.0-or-later

package io.github.zadrya.app

import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.IOException
import java.nio.file.Files
import java.nio.file.StandardCopyOption
import java.util.concurrent.Executor
import java.util.concurrent.Executors
import kotlin.random.Random

/**
 * One drawing of the live display. Both numbers are random: they say nothing of
 * the journal, and the system keeps them with the notification.
 */
data class PostedDisplay(
    /** The same from a start until its end, through every change. */
    val start: Int,
    /** Of this drawing alone. */
    val version: Int
)

/** What the system does for [LiveDisplay]. Every call can throw. */
interface LiveDisplayScreen {
    /** Whether the user lets the app show it. A missing channel blocks nothing. */
    fun isAllowed(): Boolean

    /** Makes the channel, or gives the one that is there its present name. */
    fun createChannel()

    /** What is on the screen now, or null. */
    fun posted(): PostedDisplay?

    /**
     * Shows [content] in place of what is there, and has the system take it away
     * at its end. It may return before the system has done it, or when the system
     * ignores it.
     */
    fun show(content: SurfaceContent.Active, display: PostedDisplay)

    /** Takes it off the screen, perhaps after returning. */
    fun cancel()

    /**
     * Names the time in which a notification lasts: Android drops them all when
     * the phone restarts and when the app is updated.
     */
    fun life(): String
}

/**
 * Remembers without Dart why the live display is gone, in the private storage at
 * [base]: a file with no content of it, neither a name nor a time.
 */
class LiveDisplayMark(base: File) {
    enum class State { SHOWN, REMOVED, REMOVED_BY_USER }

    data class Mark(val state: State, val start: Int, val life: String)

    private val file = File(base, NAME)
    private val new = File(base, "$NAME.new")

    /** Null without one, or with one that cannot be understood. */
    fun read(): Mark? = try {
        val (state, start, life) = file.readText().split('\n')
        Mark(State.valueOf(state), start.toInt(), life)
    } catch (_: IOException) {
        null
    } catch (_: RuntimeException) {
        null
    }

    /** One that cannot be written only costs the reason, never the display. */
    fun write(mark: Mark) {
        try {
            new.writeText("${mark.state}\n${mark.start}\n${mark.life}")
            Files.move(new.toPath(), file.toPath(), StandardCopyOption.REPLACE_EXISTING)
        } catch (_: IOException) {
            // See above.
        }
    }

    fun delete() {
        Files.deleteIfExists(new.toPath())
        Files.deleteIfExists(file.toPath())
    }

    companion object {
        private const val NAME = "live-display"
    }
}

/**
 * The live display of `LiveDisplayPort` in Dart, as an ongoing notification
 * (docs/adr/0064-android-live-notification.md). Each answer is a name of
 * `LiveDisplayState` or `LiveDisplayResult`, and comes once the system has done
 * what was asked: it posts and cancels after the call returns, and drops a
 * change without a word when there are too many.
 */
class LiveDisplay(
    base: File,
    private val screen: LiveDisplayScreen,
    private val history: NotificationHistory,
    private val now: () -> Long = System::currentTimeMillis,
    private val pause: () -> Unit = { Thread.sleep(PAUSE_MILLIS) }
) {
    private val mark = LiveDisplayMark(base)
    private val wipe = WipeMarker(base)

    fun look(): String {
        if (screen.posted() != null) return "onShow"
        if (!screen.isAllowed()) return "notAllowed"
        val last = mark.read()
        return when (last?.state) {
            LiveDisplayMark.State.REMOVED_BY_USER -> "endedByUser"

            LiveDisplayMark.State.SHOWN if last.life != screen.life() -> "endedBySystem"

            // Swiped away or at its end, which Android tells in the same way,
            // or gone with a forced stop.
            else -> "nothing"
        }
    }

    fun start(content: SurfaceContent): String {
        if (wipe.mayBePending()) return "refused"
        if (!screen.isAllowed()) return "notAllowed"
        // After a wipe only now is it known that the user had blocked it.
        screen.createChannel()
        if (!screen.isAllowed()) return "notAllowed"
        val visible = content.visibleAt(now()) as? SurfaceContent.Active ?: return "refused"
        prepare(visible)
        val before = mark.read()
        val start = Random.nextInt()
        // First: the user can take it away as soon as it is there.
        mark.write(LiveDisplayMark.Mark(LiveDisplayMark.State.SHOWN, start, screen.life()))
        if (post(visible, start)) return "done"
        if (before == null) mark.delete() else mark.write(before)
        return "failed"
    }

    fun update(content: SurfaceContent): String {
        if (wipe.mayBePending()) return "refused"
        val posted = screen.posted() ?: return if (screen.isAllowed()) "gone" else "notAllowed"
        val visible = content.visibleAt(now()) as? SurfaceContent.Active
            ?: return if (end() == "done") "gone" else "failed"
        prepare(visible)
        return if (post(visible, posted.start)) "done" else "failed"
    }

    fun end(): String {
        screen.cancel()
        if (wipe.mayBePending()) history.wiped(CHANNEL)
        if (!comesTrue { screen.posted() == null }) return "failed"
        history.ended(CHANNEL)
        mark.delete()
        return "done"
    }

    /**
     * The one that began with [start] was taken away, [byUser] when that is
     * certain. A change that was on its way may have brought it back, and the
     * button does not remove it by itself.
     */
    fun removed(start: Int, byUser: Boolean) {
        val isPosted = screen.posted()?.start == start
        if (isPosted) screen.cancel()
        if (wipe.mayBePending()) return
        val last = mark.read()
        val isAboutIt = if (last == null) isPosted else last.start == start
        if (!isAboutIt || last?.state == LiveDisplayMark.State.REMOVED_BY_USER) return
        val state =
            if (byUser) LiveDisplayMark.State.REMOVED_BY_USER else LiveDisplayMark.State.REMOVED
        mark.write(LiveDisplayMark.Mark(state, start, screen.life()))
    }

    /**
     * Names are hidden: removes those of earlier ones from the history. While one
     * is on show this waits for the [update] or the [end] that follows.
     */
    fun namesHidden() {
        if (wipe.mayBePending()) return
        if (screen.posted() == null) {
            history.namesHidden(CHANNEL)
        } else {
            history.namesHiddenOnShow(CHANNEL)
        }
    }

    /** Without a name, a change alone would leave an earlier one in the history. */
    private fun prepare(content: SurfaceContent.Active) =
        if (content.named != null) history.willName(CHANNEL) else history.namesHidden(CHANNEL)

    private fun post(content: SurfaceContent.Active, start: Int): Boolean {
        val display = PostedDisplay(start, Random.nextInt())
        screen.show(content, display)
        return comesTrue { screen.posted() == display }
    }

    private fun comesTrue(condition: () -> Boolean): Boolean {
        repeat(TRIES) {
            if (condition()) return true
            pause()
        }
        return condition()
    }

    companion object {
        /** Its notification channel. */
        const val CHANNEL = "live_display"

        /** Two seconds at most: the system answers in milliseconds. */
        const val TRIES = 40

        /**
         * The number of the intents of the one that began with [start]. Android
         * keeps one intent for each, so a start that fails would otherwise change
         * those of the one that stays.
         */
        fun requestCode(start: Int) = start

        private const val PAUSE_MILLIS = 50L
    }
}

/**
 * The method channel of `AndroidLiveDisplay` in Dart: `look`, `start` and
 * `update` with the bytes of a content (ADR 0053), and `end`. An error is an
 * answer too, and nothing of it leaves here: `unknown` for `look`, else `failed`.
 *
 * The calls of every engine of the process, and what [LiveDisplayReceiver] hears,
 * run in [QUEUE], one at a time. [answers] gives them back, on the main thread.
 */
class LiveDisplayHandler(
    private val answers: Executor,
    /** The live display, which can need the disk. */
    private val display: () -> LiveDisplay
) : MethodChannel.MethodCallHandler {
    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        val bytes = call.arguments
        QUEUE.execute {
            val answer = when {
                call.method == "look" -> answerOr("unknown") { it.look() }

                call.method == "start" && bytes is ByteArray ->
                    answerOr("failed") { it.start(SurfaceContent.of(bytes)) }

                call.method == "update" && bytes is ByteArray ->
                    answerOr("failed") { it.update(SurfaceContent.of(bytes)) }

                call.method == "end" -> answerOr("failed") { it.end() }

                else -> null
            }
            answers.execute {
                if (answer == null) result.notImplemented() else result.success(answer)
            }
        }
    }

    private fun answerOr(failure: String, call: (LiveDisplay) -> String): String = try {
        call(display())
    } catch (_: Exception) {
        failure
    }

    companion object {
        const val CHANNEL = "io.github.zadrya.app/live_display"

        /** One for the process, away from the main thread, as it waits. */
        internal val QUEUE = Executors.newSingleThreadExecutor { Thread(it, "live-display") }
    }
}
