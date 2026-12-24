// SPDX-License-Identifier: GPL-3.0-or-later

package io.github.zadrya.app

import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.testng.Assert.assertEquals
import org.testng.Assert.assertNull
import org.testng.Assert.assertTrue
import org.testng.Assert.expectThrows
import org.testng.annotations.Test

class AppIconsTest {
    private val pairs = AppIcon.entries.flatMap { from -> AppIcon.entries.map { from to it } }

    @Test
    fun `leaves exactly the chosen icon, with one call or with several`() {
        for (atomic in listOf(true, false)) {
            for ((from, to) in pairs) {
                val entries = FakeEntries(setOf(from), atomic)
                AppIcons(entries).choose(to)
                assertEquals(entries.enabled, setOf(to), "$from to $to")
            }
        }
    }

    @Test
    fun `choosing the icon in use changes nothing`() {
        val entries = FakeEntries(setOf(AppIcon.BLUE), atomic = true)
        AppIcons(entries).choose(AppIcon.BLUE)
        assertEquals(entries.calls, 0)
    }

    @Test
    fun `one call at once never shows two icons`() {
        for ((from, to) in pairs) {
            val entries = FakeEntries(setOf(from), atomic = true)
            AppIcons(entries).choose(to)
            assertTrue(entries.seen.all { it.size == 1 }, "$from to $to")
        }
    }

    /** From every start, also the broken ones, and killed after any call. */
    @Test
    fun `is never without an icon, and the next start has exactly one`() {
        for (enabled in subsets()) {
            for (to in AppIcon.entries) {
                for (killedAfter in 0..AppIcon.entries.size) {
                    val entries = FakeEntries(enabled, atomic = false, killedAfter)
                    try {
                        AppIcons(entries).choose(to)
                    } catch (_: Killed) {
                        // The process ended here.
                    }
                    val why = "$enabled to $to, killed after $killedAfter"
                    assertTrue(entries.seen.all { it.isNotEmpty() }, why)

                    entries.killedAfter = null
                    AppIcons(entries).repair()
                    assertEquals(entries.enabled.size, 1, why)
                }
            }
        }
    }

    @Test
    fun `a repair goes back to the main icon, and leaves a choice alone`() {
        for (enabled in subsets()) {
            val entries = FakeEntries(enabled, atomic = false)
            AppIcons(entries).repair()
            val expected = if (enabled.size == 1) enabled else setOf(AppIcon.MAIN)
            assertEquals(entries.enabled, expected)
        }
    }

    @Test
    fun `answers with what the system says`() {
        val entries = FakeEntries(setOf(AppIcon.GOLD), atomic = true)
        assertEquals(ask(entries, "current"), "gold")
        assertEquals(ask(entries, "choose", "light"), "light")
        assertEquals(ask(entries, "current"), "light")
        assertNull(ask(FakeEntries(emptySet(), atomic = true), "current"))
    }

    @Test
    fun `an unknown icon or call changes nothing`() {
        val entries = FakeEntries(setOf(AppIcon.GOLD), atomic = true)
        for ((method, id) in listOf("choose" to "red", "choose" to null, "other" to "main")) {
            assertEquals(ask(entries, method, id), "not implemented")
        }
        assertEquals(entries.calls, 0)
    }

    @Test
    fun `a refusal of the system is an error without its text`() {
        val entries = object : LauncherEntries {
            override fun isEnabled(icon: AppIcon) = icon == AppIcon.MAIN

            override fun enableOnly(icon: AppIcon) = throw SecurityException("private")

            override fun set(icon: AppIcon, enabled: Boolean) = Unit
        }
        assertEquals(ask(entries, "choose", "blue"), "error refused null null")
    }

    @Test
    fun `a kill is not a refusal`() {
        expectThrows(Killed::class.java) {
            FakeEntries(setOf(AppIcon.MAIN), atomic = false, 0).set(AppIcon.GOLD, true)
        }
    }

    private fun subsets() = (0 until (1 shl AppIcon.entries.size)).map { bits ->
        AppIcon.entries.filter { bits shr it.ordinal and 1 == 1 }.toSet()
    }

    private fun ask(entries: LauncherEntries, method: String, id: String? = null): Any? {
        var answer: Any? = "nothing"
        AppIconHandler(AppIcons(entries)).onMethodCall(
            MethodCall(method, id),
            object : MethodChannel.Result {
                override fun success(result: Any?) {
                    answer = result
                }

                override fun error(code: String, message: String?, details: Any?) {
                    answer = "error $code $message $details"
                }

                override fun notImplemented() {
                    answer = "not implemented"
                }
            }
        )
        return answer
    }
}

private class Killed : Error()

/** The entries of a device; the process ends before call [killedAfter] + 1. */
private class FakeEntries(
    var enabled: Set<AppIcon>,
    private val atomic: Boolean,
    var killedAfter: Int? = null
) : LauncherEntries {
    var calls = 0

    /** What a launcher could show after each change. */
    val seen = mutableListOf<Set<AppIcon>>()

    override fun isEnabled(icon: AppIcon) = icon in enabled

    override fun enableOnly(icon: AppIcon): Boolean {
        if (atomic) change(setOf(icon))
        return atomic
    }

    override fun set(icon: AppIcon, enabled: Boolean) =
        change(if (enabled) this.enabled + icon else this.enabled - icon)

    private fun change(to: Set<AppIcon>) {
        if (calls == killedAfter) throw Killed()
        calls++
        enabled = to
        seen += to
    }
}
