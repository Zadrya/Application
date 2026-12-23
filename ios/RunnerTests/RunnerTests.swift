// SPDX-License-Identifier: GPL-3.0-or-later

import Flutter
import UIKit
import XCTest

@testable import Runner

/// Tests for `BackupExclusion` and `BackupExclusionChannel`
/// (ios/Runner/BackupExclusion.swift), over a temporary stand-in for
/// Application Support.
final class BackupExclusionTests: XCTestCase {
  private var root: URL!
  private var support: URL!

  override func setUpWithError() throws {
    root = FileManager.default.temporaryDirectory
      .appendingPathComponent("backup-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    // Not created: the first call must create it (missing parent).
    support = root.appendingPathComponent("Application Support", isDirectory: true)
  }

  override func tearDownWithError() throws {
    try? FileManager.default.removeItem(at: root)
  }

  private var exclusion: BackupExclusion { BackupExclusion(base: support) }

  private func path(_ relative: String) -> String {
    support.appendingPathComponent(relative, isDirectory: true).path
  }

  /// The flag as the file system reports it, read from a new URL.
  private func flag(_ path: String) throws -> Bool? {
    var url = URL(fileURLWithPath: path, isDirectory: true)
    url.removeAllCachedResourceValues()
    return try url.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup
  }

  private func isDirectory(_ path: String) -> Bool {
    var directory: ObjCBool = false
    return FileManager.default.fileExists(atPath: path, isDirectory: &directory)
      && directory.boolValue
  }

  private func assertFails(
    _ code: BackupExclusionError.Code, file: StaticString = #filePath, line: UInt = #line,
    _ body: () throws -> Void
  ) {
    XCTAssertThrowsError(try body(), file: file, line: line) { error in
      XCTAssertEqual((error as? BackupExclusionError)?.code, code, file: file, line: line)
    }
  }

  // MARK: create, set, read back

  func testCreatesSetsAndReadsBack() throws {
    let database = path("database")

    try exclusion.ensureExcluded(path: database)

    XCTAssertTrue(isDirectory(database))
    XCTAssertEqual(try flag(database), true)
    XCTAssertTrue(try exclusion.isExcluded(path: database))
  }

  func testCreatesTheMissingParents() throws {
    XCTAssertFalse(FileManager.default.fileExists(atPath: support.path))
    let datasets = path("datasets/releases/1.0.0")

    try exclusion.ensureExcluded(path: datasets)

    XCTAssertTrue(isDirectory(support.path))
    XCTAssertTrue(isDirectory(datasets))
    XCTAssertEqual(try flag(datasets), true)
  }

  func testExcludesAnExistingDirectoryAndIsIdempotent() throws {
    let database = path("database")
    try FileManager.default.createDirectory(
      atPath: database, withIntermediateDirectories: true)
    XCTAssertFalse(try exclusion.isExcluded(path: database))

    try exclusion.ensureExcluded(path: database)
    try exclusion.ensureExcluded(path: database)

    XCTAssertTrue(try exclusion.isExcluded(path: database))
  }

  func testAcceptsTheBaseItself() throws {
    try exclusion.ensureExcluded(path: support.path)

    XCTAssertEqual(try flag(support.path), true)
  }

  func testIsExcludedCreatesNothing() throws {
    let missing = path("missing")

    XCTAssertFalse(try exclusion.isExcluded(path: missing))
    XCTAssertFalse(FileManager.default.fileExists(atPath: missing))
  }

  // MARK: refused paths

  func testRefusesAPathOutsideTheBase() throws {
    assertFails(.outsideApplicationSupport) {
      try self.exclusion.ensureExcluded(path: self.root.appendingPathComponent("other").path)
    }
    // A sibling whose name starts with the base's name is still outside.
    assertFails(.outsideApplicationSupport) {
      try self.exclusion.ensureExcluded(path: self.support.path + " Copy/database")
    }
    XCTAssertFalse(FileManager.default.fileExists(atPath: root.appendingPathComponent("other").path))
  }

  func testRefusesRelativeAndDotPaths() throws {
    assertFails(.invalidPath) { try self.exclusion.ensureExcluded(path: "database") }
    assertFails(.invalidPath) { try self.exclusion.ensureExcluded(path: self.path("a") + "/../../escape") }
    assertFails(.invalidPath) { try self.exclusion.isExcluded(path: self.path("a") + "/./b") }
    assertFails(.invalidPath) { try self.exclusion.ensureExcluded(path: "") }
  }

  func testRefusesASymbolicLinkThatLeavesTheBase() throws {
    let outside = root.appendingPathComponent("outside", isDirectory: true)
    try FileManager.default.createDirectory(at: outside, withIntermediateDirectories: true)
    try FileManager.default.createDirectory(at: support, withIntermediateDirectories: true)
    try FileManager.default.createSymbolicLink(
      atPath: path("link"), withDestinationPath: outside.path)

    assertFails(.outsideApplicationSupport) {
      try self.exclusion.ensureExcluded(path: self.path("link/database"))
    }
    XCTAssertEqual(try flag(outside.path), false)
    XCTAssertFalse(FileManager.default.fileExists(atPath: outside.appendingPathComponent("database").path))
  }

  func testRefusesADanglingSymbolicLinkThatPointsOutside() throws {
    // The link exists but its target does not, so the first check cannot
    // resolve it: createDirectory must refuse it, and nothing is created at
    // the target.
    let outside = root.appendingPathComponent("outside", isDirectory: true)
    try FileManager.default.createDirectory(at: support, withIntermediateDirectories: true)
    try FileManager.default.createSymbolicLink(
      atPath: path("link"), withDestinationPath: outside.path)

    assertFails(.createFailed) { try self.exclusion.ensureExcluded(path: self.path("link/database")) }
    assertFails(.createFailed) { try self.exclusion.ensureExcluded(path: self.path("link")) }
    XCTAssertFalse(FileManager.default.fileExists(atPath: outside.path))
    XCTAssertFalse(try exclusion.isExcluded(path: path("link")))
  }

  func testFailsWhenAFileIsAtThePath() throws {
    try FileManager.default.createDirectory(at: support, withIntermediateDirectories: true)
    let database = path("database")
    XCTAssertTrue(FileManager.default.createFile(atPath: database, contents: Data()))

    assertFails(.createFailed) { try self.exclusion.ensureExcluded(path: database) }
  }

  func testFailsWhenAFileIsInPlaceOfAParent() throws {
    try FileManager.default.createDirectory(at: support, withIntermediateDirectories: true)
    let database = path("database")
    XCTAssertTrue(FileManager.default.createFile(atPath: database, contents: Data()))

    // FileManager's error, reported by domain and code.
    XCTAssertThrowsError(try exclusion.ensureExcluded(path: database + "/nested")) { error in
      let failure = error as? BackupExclusionError
      XCTAssertEqual(failure?.code, .createFailed)
      XCTAssertTrue(failure?.message.hasPrefix(NSCocoaErrorDomain) ?? false, failure?.message ?? "")
    }
  }

  // MARK: aliases of the base (/var and /private/var on iOS)

  /// A directory and a symbolic link to it, as two spellings of one base.
  private func aliases() throws -> (real: URL, alias: URL) {
    let real = root.appendingPathComponent("real", isDirectory: true)
    try FileManager.default.createDirectory(at: real, withIntermediateDirectories: true)
    let alias = root.appendingPathComponent("alias", isDirectory: true)
    try FileManager.default.createSymbolicLink(at: alias, withDestinationURL: real)
    return (real, alias)
  }

  func testAcceptsTheRealSpellingOfAnAliasedBase() throws {
    let (real, alias) = try aliases()
    let exclusion = BackupExclusion(base: alias.appendingPathComponent("Application Support"))
    let database = real.appendingPathComponent("Application Support/database").path

    try exclusion.ensureExcluded(path: database)

    XCTAssertEqual(try flag(database), true)
    XCTAssertTrue(try exclusion.isExcluded(path: database))
  }

  func testAcceptsTheAliasSpellingOfARealBase() throws {
    let (real, alias) = try aliases()
    let exclusion = BackupExclusion(base: real.appendingPathComponent("Application Support"))
    let database = alias.appendingPathComponent("Application Support/datasets/1").path

    try exclusion.ensureExcluded(path: database)

    XCTAssertEqual(try flag(database), true)
  }

  // MARK: channel

  private func respond(_ method: String, _ arguments: Any?) -> Any {
    BackupExclusionChannel.respond(
      to: FlutterMethodCall(methodName: method, arguments: arguments)
    ) { self.exclusion }
  }

  func testChannelName() {
    XCTAssertEqual(BackupExclusionChannel.name, "io.github.zadrya.app/backup")
  }

  func testChannelEnsureExcludedAnswersTrue() throws {
    let database = path("database")

    XCTAssertEqual(respond("ensureExcluded", ["path": database]) as? Bool, true)
    XCTAssertEqual(try flag(database), true)
    XCTAssertEqual(respond("isExcluded", ["path": database]) as? Bool, true)
    XCTAssertEqual(respond("isExcluded", ["path": path("other")]) as? Bool, false)
  }

  func testChannelErrorsCarryTheDartCodes() {
    let outside = respond("ensureExcluded", ["path": root.appendingPathComponent("x").path])
    XCTAssertEqual((outside as? FlutterError)?.code, "outsideApplicationSupport")
    XCTAssertEqual((respond("ensureExcluded", nil) as? FlutterError)?.code, "invalidPath")
    XCTAssertEqual((respond("ensureExcluded", ["path": 3]) as? FlutterError)?.code, "invalidPath")

    let unavailable = BackupExclusionChannel.respond(
      to: FlutterMethodCall(methodName: "ensureExcluded", arguments: ["path": path("database")])
    ) { throw BackupExclusionError(code: .createFailed, message: "no Application Support") }
    XCTAssertEqual((unavailable as? FlutterError)?.code, "createFailed")
    XCTAssertEqual((unavailable as? FlutterError)?.message, "no Application Support")

    let unexpected = BackupExclusionChannel.respond(
      to: FlutterMethodCall(methodName: "isExcluded", arguments: ["path": path("database")])
    ) { throw CocoaError(.fileReadUnknown) }
    XCTAssertEqual((unexpected as? FlutterError)?.code, "unexpected")
  }

  func testChannelRejectsUnknownMethods() {
    XCTAssertTrue((respond("deleteEverything", nil) as AnyObject) === FlutterMethodNotImplemented)
  }
}

/// Tests for `SecureScreen` and `SecureScreenChannel`
/// (ios/Runner/SecureScreen.swift), over a private notification center.
final class SecureScreenTests: XCTestCase {
  private var center: NotificationCenter!
  private var screen: SecureScreen!
  private var window: UIWindow!

  override func setUp() {
    super.setUp()
    center = NotificationCenter()
    screen = SecureScreen(center: center)
    window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 640))
  }

  override func tearDown() {
    screen.disable()
    super.tearDown()
  }

  private func respond(_ method: String) -> Any? {
    SecureScreenChannel.respond(
      to: FlutterMethodCall(methodName: method, arguments: nil), screen: screen)
  }

  func testChannelName() {
    XCTAssertEqual(SecureScreenChannel.name, "io.github.zadrya.app/secure_screen")
  }

  func testChannelEnablesAndDisables() {
    XCTAssertNil(respond("enable"))
    XCTAssertTrue(screen.isEnabled)
    XCTAssertNil(respond("disable"))
    XCTAssertFalse(screen.isEnabled)
  }

  func testChannelRejectsUnknownMethods() {
    XCTAssertTrue((respond("screenshot") as AnyObject) === FlutterMethodNotImplemented)
  }

  func testNotEnabledObservesNothing() {
    center.post(name: UIScene.willDeactivateNotification, object: nil)

    XCTAssertFalse(screen.isEnabled)
    XCTAssertFalse(screen.isCovered)
  }

  func testCoverIsOpaqueFullSizeAndAddedOnce() {
    screen.enable()
    screen.cover([window])
    screen.cover([window])

    XCTAssertEqual(window.subviews.count, 1)
    let cover = window.subviews[0]
    XCTAssertTrue(cover.isOpaque)
    XCTAssertEqual(cover.frame, window.bounds)
    XCTAssertEqual(cover.backgroundColor, .systemBackground)
  }

  func testActivationRemovesTheCover() {
    screen.enable()
    screen.cover([window])

    center.post(name: UIScene.didActivateNotification, object: nil)

    XCTAssertFalse(screen.isCovered)
    XCTAssertTrue(window.subviews.isEmpty)
    XCTAssertTrue(screen.isEnabled)
  }

  func testDisableRemovesTheCoverAndTheObservers() {
    screen.enable()
    screen.enable()
    screen.cover([window])

    screen.disable()

    XCTAssertFalse(screen.isEnabled)
    XCTAssertTrue(window.subviews.isEmpty)
    // A deactivation after disable covers nothing.
    center.post(name: UIScene.willDeactivateNotification, object: nil)
    XCTAssertFalse(screen.isCovered)
  }
}

/// Whether the container of the app group, which the app will share with its
/// widgets, resolves where the tests run (docs/adr/0057-ios-widget-extension.md).
///
/// A pass means yes and a failure means no: do not turn the failure into a
/// skip, because the design of the shared data depends on the answer. The
/// "app group:" line says what was found, and tool/ios-native-test.sh shows
/// it. It also asks for a group that no entitlement names: when that one
/// resolves too, the simulator does not check entitlements, and a pass says
/// nothing about a signed app on a device. Nothing is written.
final class AppGroupTests: XCTestCase {
  func testTheAppGroupContainerResolves() {
    let files = FileManager.default
    let declared = files.containerURL(
      forSecurityApplicationGroupIdentifier: "group.io.github.zadrya.app")
    let undeclared = files.containerURL(
      forSecurityApplicationGroupIdentifier: "group.io.github.zadrya.app.undeclared")
    let exists = declared.map { files.fileExists(atPath: $0.path) } ?? false
    let found =
      "app group: container \(declared?.path ?? "nil"), exists on disk: \(exists), "
      + "undeclared group \(undeclared?.path ?? "nil")"
    print(found)
    // Otherwise the line can stay in the buffer when the app is stopped.
    fflush(stdout)
    XCTAssertNotNil(
      declared,
      "\(found). The container does not resolve in this build: with "
        + "CODE_SIGNING_ALLOWED=NO Xcode leaves the entitlements out")
    XCTAssertTrue(exists, "\(found). The container resolves to a missing directory")
  }
}
