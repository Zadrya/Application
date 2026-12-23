package io.github.zadrya.app

import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.TimeZone

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // The device's IANA zone, stored with each new ingestion
        // (docs/adr/0026-journal-data-layer.md). Without this handler Dart
        // falls back to UTC and says so.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, TIME_ZONE_CHANNEL)
            .setMethodCallHandler { call, result ->
                if (call.method == "currentZoneId") {
                    result.success(TimeZone.getDefault().id)
                } else {
                    result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, LostPickHandler.CHANNEL)
            .setMethodCallHandler(LostPickHandler(applicationContext))
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, NotificationDataHandler.CHANNEL)
            .setMethodCallHandler(NotificationDataHandler(applicationContext))
        // Only the export and import password screens turn this on
        // (docs/adr/0039-export-kdf-and-cipher.md, "Protecting the password
        // screens"): FLAG_SECURE blocks screenshots and recordings and blanks
        // the Recents thumbnail. Dart counts the users, so each call simply
        // sets or clears the flag, on the UI thread.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, SECURE_SCREEN_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "enable" -> runOnUiThread {
                        window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
                        result.success(null)
                    }

                    "disable" -> runOnUiThread {
                        window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                        result.success(null)
                    }

                    else -> result.notImplemented()
                }
            }
    }

    private companion object {
        const val TIME_ZONE_CHANNEL = "io.github.zadrya.app/time_zone"
        const val SECURE_SCREEN_CHANNEL = "io.github.zadrya.app/secure_screen"
    }
}
