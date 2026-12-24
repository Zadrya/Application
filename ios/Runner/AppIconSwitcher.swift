// SPDX-License-Identifier: GPL-3.0-or-later

import Flutter
import UIKit

/// The icons of the app (docs/adr/0059-app-icons.md). The names are those of
/// `AppIcon` in Dart.
enum AppIcon: String, CaseIterable {
  case main, light, blue, gold

  /// The icon set in `Assets.xcassets`, or nil for the main one, which is how
  /// UIKit names it.
  var assetName: String? {
    self == .main ? nil : "AppIcon-\(rawValue)"
  }
}

/// What the switcher asks of the system, as closures, so that the tests do
/// not change the icon of the simulator.
@MainActor
struct AlternateIconSystem {
  var isSupported: () -> Bool
  var assetName: () -> String?
  /// Calls back on the main thread, with whether the system accepted.
  var setAssetName: (String?, @escaping (Bool) -> Void) -> Void

  static let uiKit = AlternateIconSystem(
    isSupported: { UIApplication.shared.supportsAlternateIcons },
    assetName: { UIApplication.shared.alternateIconName },
    setAssetName: { name, completion in
      // The system tells the user in an alert of its own, which stays.
      UIApplication.shared.setAlternateIconName(name) { error in
        let accepted = error == nil
        DispatchQueue.main.async { completion(accepted) }
      }
    }
  )
}

/// Answers `AppIconSwitcher` of Dart. The system keeps the choice; nothing is
/// stored here.
@MainActor
enum AppIconChannel {
  static let name = "io.github.zadrya.app/app_icon"

  static func register(with messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: name, binaryMessenger: messenger)
    // Handlers run on the main thread, where UIKit must be used.
    channel.setMethodCallHandler { call, result in
      respond(to: call, system: .uiKit, result: result)
    }
  }

  /// Answers `call` with the icon the system reports, also after a change; an
  /// error says nothing of the reason. "Not implemented" means that this
  /// system has no other icons.
  static func respond(
    to call: FlutterMethodCall, system: AlternateIconSystem, result: @escaping FlutterResult
  ) {
    guard system.isSupported() else {
      result(FlutterMethodNotImplemented)
      return
    }
    switch call.method {
    case "current":
      result(current(system))
    case "choose":
      guard let icon = (call.arguments as? String).flatMap(AppIcon.init(rawValue:)) else {
        result(FlutterMethodNotImplemented)
        return
      }
      system.setAssetName(icon.assetName) { accepted in
        result(accepted ? current(system) : refused)
      }
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  /// Nil for a name this version does not know.
  private static func current(_ system: AlternateIconSystem) -> String? {
    let assetName = system.assetName()
    return AppIcon.allCases.first { $0.assetName == assetName }?.rawValue
  }

  private static var refused: FlutterError {
    FlutterError(code: "refused", message: nil, details: nil)
  }
}
