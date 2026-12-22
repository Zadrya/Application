// SPDX-License-Identifier: GPL-3.0-or-later

package io.github.zadrya.app

import android.content.Context
import android.os.Handler
import android.os.Looper
import com.mr.flutter.plugin.filepicker.LostDataStore
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Deletes what file_picker keeps about a pick that outlived its activity: the
 * name and address of the picked file (docs/adr/0043-wiping-all-data.md,
 * "What is deleted"). Dart calls it through `LostPickData`.
 *
 * It must be called on the main thread, not on a background task queue: the
 * plugin learns there that a pick was lost, before any call of the new Dart
 * side runs, so this never answers just before such a copy starts.
 */
class LostPickHandler(private val context: Context) : MethodChannel.MethodCallHandler {
    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        if (call.method != "clear") {
            result.notImplemented()
            return
        }
        // The plugin answers at once, or, while it still copies the file of
        // such a pick, once it has stored the outcome: deleting earlier would
        // let it write the name again. It can answer on a background thread.
        LostDataStore.retrieve(
            context,
            object : MethodChannel.Result {
                override fun success(lost: Any?) = deleteAndAnswer(result)

                override fun error(code: String, message: String?, details: Any?) =
                    deleteAndAnswer(result)

                override fun notImplemented() = deleteAndAnswer(result)
            },
        )
    }

    private fun deleteAndAnswer(result: MethodChannel.Result) {
        // The plugin writes with apply(), which reaches the disk later.
        // commit() runs after those writes, so none can bring the file back
        // once it is deleted. Its own result does not matter (a full disk
        // refuses it): only whether the file is gone does.
        context.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE).edit().clear().commit()
        val gone = context.deleteSharedPreferences(PREFERENCES)
        Handler(Looper.getMainLooper()).post { result.success(gone) }
    }

    companion object {
        const val CHANNEL = "io.github.zadrya.app/lost_pick"

        // LostDataStore.PREFS_NAME, which is private. Never another name: the
        // encrypted database key is in shared_prefs too.
        private const val PREFERENCES = "flutter_file_picker_lost_data"
    }
}
