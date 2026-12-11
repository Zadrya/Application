package io.github.zadrya.app

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.TimeZone

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // The device's IANA zone, stored with each new ingestion
        // (docs/adr/0024-journal-data-layer.md). Without this handler Dart
        // falls back to UTC and says so.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, TIME_ZONE_CHANNEL)
            .setMethodCallHandler { call, result ->
                if (call.method == "currentZoneId") {
                    result.success(TimeZone.getDefault().id)
                } else {
                    result.notImplemented()
                }
            }
    }

    private companion object {
        const val TIME_ZONE_CHANNEL = "io.github.zadrya.app/time_zone"
    }
}
