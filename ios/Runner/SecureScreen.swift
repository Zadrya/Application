// SPDX-License-Identifier: GPL-3.0-or-later

import Flutter
import UIKit

/// Hides the export and import password screens from the app switcher
/// (docs/adr/0039-export-kdf-and-cipher.md, "Protecting the password screens").
///
/// While enabled, an opaque view covers every window of a scene that is
/// about to become inactive, so the snapshot iOS takes for the app switcher
/// shows nothing, and it is removed when the scene is active again. The app
/// is scene based (`SceneDelegate`), so it observes the `UIScene`
/// notifications, which the `UIApplication` ones are not guaranteed to
/// match. iOS has no API to block a screenshot. When not enabled, nothing is
/// observed and nothing changes.
final class SecureScreen {
  private let center: NotificationCenter
  private var observers: [NSObjectProtocol] = []
  private var covers: [UIView] = []

  init(center: NotificationCenter = .default) {
    self.center = center
  }

  var isEnabled: Bool { !observers.isEmpty }
  var isCovered: Bool { !covers.isEmpty }

  /// Starts observing; a second call changes nothing (Dart counts the users).
  /// UIKit posts the scene notifications on the main thread, and with no
  /// queue the observers run there, before the post returns.
  func enable() {
    guard observers.isEmpty else { return }
    observers = [
      center.addObserver(
        forName: UIScene.willDeactivateNotification, object: nil, queue: nil
      ) { [weak self] notification in
        self?.cover((notification.object as? UIWindowScene)?.windows ?? [])
      },
      center.addObserver(
        forName: UIScene.didActivateNotification, object: nil, queue: nil
      ) { [weak self] _ in
        self?.uncover()
      },
    ]
  }

  /// Stops observing and removes any cover.
  func disable() {
    observers.forEach { center.removeObserver($0) }
    observers = []
    uncover()
  }

  /// Covers each of `windows` with an opaque view, once.
  func cover(_ windows: [UIWindow]) {
    for window in windows where !covers.contains(where: { $0.superview === window }) {
      let view = UIView(frame: window.bounds)
      view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
      view.backgroundColor = .systemBackground
      view.isOpaque = true
      window.addSubview(view)
      covers.append(view)
    }
  }

  func uncover() {
    covers.forEach { $0.removeFromSuperview() }
    covers = []
  }
}

enum SecureScreenChannel {
  static let name = "io.github.zadrya.app/secure_screen"

  static func register(with messenger: FlutterBinaryMessenger, screen: SecureScreen) {
    let channel = FlutterMethodChannel(name: name, binaryMessenger: messenger)
    // Handlers run on the main thread, where UIKit must be used.
    channel.setMethodCallHandler { call, result in
      result(respond(to: call, screen: screen))
    }
  }

  /// The answer to `call`: `nil` or `FlutterMethodNotImplemented`.
  static func respond(to call: FlutterMethodCall, screen: SecureScreen) -> Any? {
    switch call.method {
    case "enable":
      screen.enable()
      return nil
    case "disable":
      screen.disable()
      return nil
    default:
      return FlutterMethodNotImplemented
    }
  }
}
