// SPDX-License-Identifier: GPL-3.0-or-later

package io.github.zadrya.app

import android.app.Activity
import android.os.Handler
import android.os.Looper
import android.view.WindowManager
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.TimeZone

/** Every method channel of the app, one line each. */
object PlatformChannels {
    fun register(messenger: BinaryMessenger, activity: Activity) {
        fun answer(channel: String, handler: MethodChannel.MethodCallHandler) =
            MethodChannel(messenger, channel).setMethodCallHandler(handler)

        answer(TimeZoneHandler.CHANNEL, TimeZoneHandler())
        answer(LostPickHandler.CHANNEL, LostPickHandler(activity.applicationContext))
        answer(
            NotificationDataHandler.CHANNEL,
            NotificationDataHandler(activity.applicationContext)
        )
        answer(SecureScreenHandler.CHANNEL, SecureScreenHandler(activity))
        val main = Handler(Looper.getMainLooper())
        answer(
            SurfaceStoreHandler.CHANNEL,
            SurfaceStoreHandler(
                SurfaceWidgets.ofApp(activity.applicationContext),
                answers = { main.post(it) }
            ) { activity.applicationContext.filesDir }
        )
        answer(AppIconHandler.CHANNEL, AppIconHandler(AppIcons.of(activity.applicationContext)))
        answer(
            LiveDisplayHandler.CHANNEL,
            LiveDisplayHandler(answers = { main.post(it) }) {
                AndroidLiveDisplay.of(activity.applicationContext)
            }
        )
    }
}

/**
 * The device's IANA zone, stored with each new ingestion
 * (docs/adr/0026-journal-data-layer.md). Without this handler Dart falls back
 * to UTC and says so.
 */
private class TimeZoneHandler : MethodChannel.MethodCallHandler {
    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        if (call.method == "currentZoneId") {
            result.success(TimeZone.getDefault().id)
        } else {
            result.notImplemented()
        }
    }

    companion object {
        const val CHANNEL = "io.github.zadrya.app/time_zone"
    }
}

/**
 * Only the export and import password screens turn this on
 * (docs/adr/0039-export-kdf-and-cipher.md, "Protecting the password screens"):
 * FLAG_SECURE blocks screenshots and recordings and blanks the Recents
 * thumbnail. Dart counts the users, so each call simply sets or clears the
 * flag, on the UI thread.
 */
private class SecureScreenHandler(private val activity: Activity) :
    MethodChannel.MethodCallHandler {
    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "enable" -> activity.runOnUiThread {
                activity.window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
                result.success(null)
            }

            "disable" -> activity.runOnUiThread {
                activity.window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                result.success(null)
            }

            else -> result.notImplemented()
        }
    }

    companion object {
        const val CHANNEL = "io.github.zadrya.app/secure_screen"
    }
}
