// SPDX-License-Identifier: GPL-3.0-or-later

package io.github.zadrya.app

import android.content.ContextWrapper
import android.content.SharedPreferences
import com.mr.flutter.plugin.filepicker.LostDataStore
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.lang.reflect.Proxy
import org.testng.Assert.assertEquals
import org.testng.Assert.assertTrue
import org.testng.annotations.Test

/**
 * The answer to Dart is not covered: it goes through a `Handler`, which does
 * nothing in the android.jar of unit tests.
 */
class LostPickHandlerTest {
    @Test
    fun `clear empties the picker's preferences, then deletes them`() {
        val context = RecordingContext()

        LostPickHandler(context).onMethodCall(MethodCall("clear", null), RecordingResult())

        assertEquals(context.calls.takeLast(4), listOf("edit", "clear", "commit", "delete"))
    }

    /**
     * The plugin still copies the file of a lost pick, and stores its name
     * when it is done (docs/adr/0043-wiping-all-data.md). Only a private field
     * says so, and the request that sets it needs a JSON parser, which the
     * android.jar of unit tests does not have.
     */
    @Test
    fun `clear waits for the picker to store a pick it still copies`() {
        val context = RecordingContext()
        val restoring = LostDataStore::class.java.getDeclaredField("restoring")
        restoring.isAccessible = true
        restoring.setBoolean(LostDataStore, true)

        LostPickHandler(context).onMethodCall(MethodCall("clear", null), RecordingResult())
        val whileCopying = context.calls.toList()
        LostDataStore.finishRestore(context, null)

        assertEquals(whileCopying, emptyList<String>())
        assertEquals(context.calls.takeLast(4), listOf("edit", "clear", "commit", "delete"))
    }

    /** The encrypted database key is in another file of shared_prefs. */
    @Test
    fun `clear touches no other preferences`() {
        val context = RecordingContext()

        LostPickHandler(context).onMethodCall(MethodCall("clear", null), RecordingResult())

        assertEquals(context.names, setOf("flutter_file_picker_lost_data"))
    }

    @Test
    fun `an unknown method is refused and touches nothing`() {
        val context = RecordingContext()
        val result = RecordingResult()

        LostPickHandler(context).onMethodCall(MethodCall("other", null), result)

        assertTrue(result.refused)
        assertEquals(context.calls, emptyList<String>())
    }
}

/** Records the preferences opened or deleted, and every call on them. */
private class RecordingContext : ContextWrapper(null) {
    val names = mutableSetOf<String>()
    val calls = mutableListOf<String>()

    private val editor = recording(SharedPreferences.Editor::class.java)
    private val preferences = recording(SharedPreferences::class.java)

    override fun getSharedPreferences(name: String, mode: Int): SharedPreferences {
        names += name
        return preferences
    }

    override fun deleteSharedPreferences(name: String): Boolean {
        names += name
        calls += "delete"
        return true
    }

    /** An empty [type]: an editor where one is due, `true` or nothing. */
    private fun <T> recording(type: Class<T>): T = type.cast(
        Proxy.newProxyInstance(type.classLoader, arrayOf(type)) { _, method, _ ->
            calls += method.name
            when (method.returnType) {
                SharedPreferences.Editor::class.java -> editor
                Boolean::class.javaPrimitiveType -> true
                else -> null
            }
        }
    )
}

private class RecordingResult : MethodChannel.Result {
    var refused = false

    override fun success(result: Any?) = Unit

    override fun error(code: String, message: String?, details: Any?) = Unit

    override fun notImplemented() {
        refused = true
    }
}
