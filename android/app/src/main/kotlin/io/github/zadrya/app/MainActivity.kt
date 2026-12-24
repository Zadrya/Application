package io.github.zadrya.app

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // A process killed between two calls can have left two icons.
        AppIcons.repairOf(applicationContext)
        PlatformChannels.register(flutterEngine.dartExecutor.binaryMessenger, this)
    }
}
