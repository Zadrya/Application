import Flutter
import UIKit
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private let secureScreen = SecureScreen()

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // flutter_local_notifications needs it to show a notification while the
    // app is in front.
    UNUserNotificationCenter.current().delegate = self as? UNUserNotificationCenterDelegate
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    // Without the channel, Dart gets a MissingPluginException and reports
    // the backup exclusion as unavailable: it never passes silently.
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "BackupExclusionChannel") {
      BackupExclusionChannel.register(with: registrar.messenger())
    }
    // The device's IANA zone, stored with each new ingestion
    // (docs/adr/0026-journal-data-layer.md). Without this handler Dart falls
    // back to UTC and says so.
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "TimeZoneChannel") {
      let channel = FlutterMethodChannel(
        name: "io.github.zadrya.app/time_zone",
        binaryMessenger: registrar.messenger()
      )
      channel.setMethodCallHandler { call, result in
        if call.method == "currentZoneId" {
          // `TimeZone.current` is cached for the life of the process;
          // `autoupdatingCurrent` follows a zone change after travel.
          result(TimeZone.autoupdatingCurrent.identifier)
        } else {
          result(FlutterMethodNotImplemented)
        }
      }
    }
    // Covers the app switcher snapshot while the export or import password
    // screen is shown (docs/adr/0039-export-kdf-and-cipher.md). Without the channel,
    // Dart reports the protection as unavailable and the screen goes on.
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "SecureScreenChannel") {
      SecureScreenChannel.register(with: registrar.messenger(), screen: secureScreen)
    }
    // The file the app shares with its widgets
    // (docs/adr/0057-ios-widget-extension.md). Without the channel, Dart
    // reports a write or a delete as failed.
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "SurfaceStoreChannel") {
      SurfaceStoreChannel.register(with: registrar.messenger())
    }
    // The choice of the app icon (docs/adr/0059-app-icons.md). Without the
    // channel, Settings does not offer it.
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "AppIconChannel") {
      AppIconChannel.register(with: registrar.messenger())
    }
    // The Live Activity (docs/adr/0057-ios-widget-extension.md). Without the
    // channel, Dart does not know what is on show and ends nothing as done.
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "LiveActivityChannel") {
      LiveActivityChannel.register(with: registrar.messenger())
    }
  }
}
