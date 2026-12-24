// SPDX-License-Identifier: GPL-3.0-or-later

import Flutter
import XCTest

@testable import Runner

/// Tests for `AppIconChannel` (ios/Runner/AppIconSwitcher.swift), over a
/// system of the test's own.
@MainActor
final class AppIconSwitcherTests: XCTestCase {
  private var isSupported = true
  private var accepts = true
  private var inUse: String?
  private var changes: [String?] = []

  private func answer(_ method: String, _ arguments: Any? = nil) -> Any? {
    let system = AlternateIconSystem(
      isSupported: { self.isSupported },
      assetName: { self.inUse },
      setAssetName: { name, completion in
        self.changes.append(name)
        if self.accepts { self.inUse = name }
        completion(self.accepts)
      }
    )
    var answers: [Any?] = []
    AppIconChannel.respond(
      to: FlutterMethodCall(methodName: method, arguments: arguments), system: system
    ) { answers.append($0) }
    XCTAssertEqual(answers.count, 1)
    return answers.first ?? nil
  }

  private func isNotImplemented(_ answer: Any?) -> Bool {
    (answer as AnyObject) === FlutterMethodNotImplemented
  }

  func testChannelName() {
    XCTAssertEqual(AppIconChannel.name, "io.github.zadrya.app/app_icon")
  }

  func testEveryIconIsChosenAndReported() {
    for icon in [AppIcon.gold, .blue, .light, .main] {
      XCTAssertEqual(answer("choose", icon.rawValue) as? String, icon.rawValue)
      XCTAssertEqual(answer("current") as? String, icon.rawValue)
    }
    XCTAssertEqual(changes, ["AppIcon-gold", "AppIcon-blue", "AppIcon-light", nil])
  }

  func testARefusalIsAnErrorWithoutItsReason() {
    accepts = false

    let error = answer("choose", "gold") as? FlutterError

    XCTAssertEqual(error?.code, "refused")
    XCTAssertNil(error?.message)
    XCTAssertNil(error?.details)
    XCTAssertEqual(answer("current") as? String, "main")
  }

  func testAnUnknownIconInUseIsNotNamed() {
    inUse = "AppIcon-red"
    XCTAssertNil(answer("current"))
  }

  func testUnknownCallsChangeNothing() {
    XCTAssertTrue(isNotImplemented(answer("choose", "red")))
    XCTAssertTrue(isNotImplemented(answer("choose")))
    XCTAssertTrue(isNotImplemented(answer("reset")))
    XCTAssertTrue(changes.isEmpty)
  }

  func testASystemWithoutOtherIconsAnswersNothing() {
    isSupported = false
    XCTAssertTrue(isNotImplemented(answer("current")))
    XCTAssertTrue(isNotImplemented(answer("choose", "gold")))
    XCTAssertTrue(changes.isEmpty)
  }

  /// The tests run inside the app, so this reads what the build put in it.
  func testTheAppHoldsEveryIcon() throws {
    let icons = try XCTUnwrap(
      Bundle.main.object(forInfoDictionaryKey: "CFBundleIcons") as? [String: Any])
    let alternates = try XCTUnwrap(icons["CFBundleAlternateIcons"] as? [String: Any])
    XCTAssertEqual(Set(alternates.keys), Set(AppIcon.allCases.compactMap(\.assetName)))
  }
}
