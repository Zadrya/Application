// SPDX-License-Identifier: GPL-3.0-or-later

import Flutter
import Foundation
import XCTest

@testable import Runner

/// Tests for `SurfaceStore` and `SurfaceStoreChannel`
/// (ios/Runner/SurfaceStore.swift) and for `SurfaceFile`, over a temporary
/// stand-in for the container of the app group, and once over the real one.
final class SurfaceStoreTests: XCTestCase {
  private let files = FileManager.default
  private var root: URL!
  private var container: URL!
  private var reloads = 0

  private let bytes = Data(
    #"{"version":1,"state":"active","lastTakenAt":1796500800000,"showUntil":1796522400000}"#.utf8)
  private let other = Data(#"{"version":1,"state":"none"}"#.utf8)

  override func setUpWithError() throws {
    root = files.temporaryDirectory.appendingPathComponent("surface-\(UUID().uuidString)")
    container = root.appendingPathComponent("container", isDirectory: true)
    try files.createDirectory(at: container, withIntermediateDirectories: true)
  }

  override func tearDownWithError() throws {
    try? files.setAttributes([.posixPermissions: 0o755], ofItemAtPath: container.path)
    try? files.removeItem(at: root)
  }

  private var store: SurfaceStore {
    SurfaceStore(container: container, reload: { self.reloads += 1 })
  }

  private var directory: URL { SurfaceFile.directory(in: container) }

  private func names(in directory: URL) throws -> [String] {
    try files.contentsOfDirectory(atPath: directory.path)
  }

  /// The flag as the file system reports it, read from a new URL.
  private func isExcluded(_ directory: URL) throws -> Bool? {
    try URL(fileURLWithPath: directory.path, isDirectory: true)
      .resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup
  }

  private func include(_ directory: URL) throws {
    var values = URLResourceValues()
    values.isExcludedFromBackup = false
    var url = directory
    try url.setResourceValues(values)
  }

  private func assertFails(
    _ code: SurfaceStoreError.Code, line: UInt = #line, _ body: () throws -> Void
  ) {
    XCTAssertThrowsError(try body(), line: line) { error in
      XCTAssertEqual(error as? SurfaceStoreError, SurfaceStoreError(code: code), line: line)
    }
  }

  // MARK: write

  func testWritesOneFileInAnExcludedDirectoryAndReloads() throws {
    try store.write(bytes)

    XCTAssertEqual(try names(in: container), ["surfaces"])
    XCTAssertEqual(try names(in: directory), ["content.json"])
    XCTAssertEqual(files.contents(atPath: SurfaceFile.url(in: container).path), bytes)
    XCTAssertEqual(try isExcluded(directory), true)
    XCTAssertEqual(reloads, 1)
    guard case .content(.active) = SurfaceFile.read(in: container) else {
      return XCTFail("the extension does not read what the app wrote")
    }
  }

  func testReplacesTheFileAndWhatAKilledWriteLeft() throws {
    try store.write(bytes)
    let left = directory.appendingPathComponent("content.json.new")
    try bytes.write(to: left)

    try store.write(other)

    XCTAssertEqual(try names(in: directory), ["content.json"])
    XCTAssertEqual(files.contents(atPath: SurfaceFile.url(in: container).path), other)
  }

  /// A simulator may not report the protection: a device does.
  func testTheFileIsReadableWhileThePhoneIsLocked() throws {
    try store.write(bytes)

    let attributes = try files.attributesOfItem(atPath: SurfaceFile.url(in: container).path)
    if let protection = attributes[.protectionKey] as? FileProtectionType {
      XCTAssertEqual(
        protection.rawValue, FileProtectionType.completeUntilFirstUserAuthentication.rawValue)
    }
  }

  func testExcludesTheDirectoryAgainBeforeAWrite() throws {
    try store.write(bytes)
    try include(directory)

    try store.write(other)

    XCTAssertEqual(try isExcluded(directory), true)
  }

  func testADirectoryThatCannotBeExcludedGetsNoFile() throws {
    // A link that leads out of the container is refused, and only the link
    // is deleted.
    let outside = root.appendingPathComponent("outside", isDirectory: true)
    try files.createDirectory(at: outside, withIntermediateDirectories: true)
    XCTAssertTrue(files.createFile(atPath: outside.appendingPathComponent("a").path, contents: nil))
    try files.createSymbolicLink(atPath: directory.path, withDestinationPath: outside.path)

    assertFails(.notExcluded) { try self.store.write(self.bytes) }

    XCTAssertEqual(try names(in: container), [])
    XCTAssertEqual(try names(in: outside), ["a"])
  }

  func testAFailedWriteLeavesNoEarlierContent() throws {
    // A directory in place of the file: the rename fails.
    try files.createDirectory(
      at: SurfaceFile.url(in: container).appendingPathComponent("a"),
      withIntermediateDirectories: true)

    assertFails(.writeFailed) { try self.store.write(self.bytes) }

    XCTAssertEqual(try names(in: container), [])
    XCTAssertEqual(reloads, 1)
  }

  // MARK: every start

  func testProtectExcludesTheDirectoryAgain() throws {
    try store.write(bytes)
    try include(directory)

    try store.protect()

    XCTAssertEqual(try isExcluded(directory), true)
    XCTAssertEqual(files.contents(atPath: SurfaceFile.url(in: container).path), bytes)
  }

  func testProtectCreatesNothing() throws {
    try store.protect()

    XCTAssertEqual(try names(in: container), [])
  }

  func testProtectDeletesWhatCannotBeExcluded() throws {
    XCTAssertTrue(files.createFile(atPath: directory.path, contents: bytes))

    try store.protect()

    XCTAssertEqual(try names(in: container), [])
  }

  // MARK: delete

  func testDeletesTheDirectoryAndReloadsAlsoWhenItIsGone() throws {
    try store.write(bytes)

    try store.delete()
    XCTAssertEqual(try names(in: container), [])
    XCTAssertEqual(SurfaceFile.read(in: container), .content(.nothing))

    // The next start repeats the step of a wipe that was killed.
    try store.delete()
    XCTAssertEqual(reloads, 3)
  }

  func testADeleteThatFailsSaysSo() throws {
    try store.write(bytes)
    try files.setAttributes([.posixPermissions: 0o555], ofItemAtPath: container.path)

    assertFails(.deleteFailed) { try self.store.delete() }
  }

  // MARK: no app group, and the real one

  func testWithoutAContainerEveryCallSaysSoAndNoneSaysDeleted() {
    let store = SurfaceStore(container: nil, reload: { self.reloads += 1 })

    assertFails(.noContainer) { try store.write(self.bytes) }
    assertFails(.noContainer) { try store.protect() }
    XCTAssertEqual(reloads, 0)
    assertFails(.noContainer) { try store.delete() }
    XCTAssertEqual(reloads, 1)
    XCTAssertEqual(SurfaceFile.read(in: nil), .content(.nothing))

    let answer = SurfaceStoreChannel.respond(
      to: FlutterMethodCall(methodName: "delete", arguments: nil), store: store)
    XCTAssertEqual((answer as? FlutterError)?.code, "noContainer")
  }

  func testWritesReadsAndDeletesInTheContainerOfTheAppGroup() throws {
    let container = try XCTUnwrap(SurfaceFile.container())
    let store = SurfaceStore(container: container, reload: {})
    defer { try? store.delete() }

    try store.write(bytes)
    XCTAssertEqual(SurfaceFile.read(), .content(SurfaceContent(bytes: bytes)))
    XCTAssertEqual(try isExcluded(SurfaceFile.directory(in: container)), true)

    try store.delete()
    XCTAssertEqual(SurfaceFile.read(), .content(.nothing))
    XCTAssertFalse(files.fileExists(atPath: SurfaceFile.directory(in: container).path))
  }

  func testTheBackupChannelStillRefusesTheContainer() throws {
    let container = try XCTUnwrap(SurfaceFile.container())
    let path = SurfaceFile.directory(in: container).path

    XCTAssertThrowsError(try BackupExclusion.applicationSupport().ensureExcluded(path: path)) {
      XCTAssertEqual(($0 as? BackupExclusionError)?.code, .outsideApplicationSupport)
    }
    XCTAssertFalse(files.fileExists(atPath: path))
  }

  // MARK: channel

  private func respond(_ method: String, _ arguments: Any? = nil) -> Any {
    SurfaceStoreChannel.respond(
      to: FlutterMethodCall(methodName: method, arguments: arguments), store: store)
  }

  func testChannelWritesProtectsAndDeletes() throws {
    XCTAssertEqual(SurfaceStoreChannel.name, "io.github.zadrya.app/surfaces")

    XCTAssertEqual(respond("write", FlutterStandardTypedData(bytes: bytes)) as? Bool, true)
    XCTAssertEqual(files.contents(atPath: SurfaceFile.url(in: container).path), bytes)
    XCTAssertEqual(respond("protect") as? Bool, true)
    XCTAssertEqual(respond("delete") as? Bool, true)
    XCTAssertEqual(try names(in: container), [])
  }

  func testChannelErrorsAreACodeAndNothingElse() throws {
    try files.createDirectory(
      at: SurfaceFile.url(in: container).appendingPathComponent("a"),
      withIntermediateDirectories: true)

    let error = respond("write", FlutterStandardTypedData(bytes: bytes)) as? FlutterError

    XCTAssertEqual(error?.code, "writeFailed")
    XCTAssertNil(error?.message)
    XCTAssertNil(error?.details)
  }

  func testChannelRejectsUnknownCalls() {
    XCTAssertTrue((respond("read") as AnyObject) === FlutterMethodNotImplemented)
    XCTAssertTrue((respond("write", "text") as AnyObject) === FlutterMethodNotImplemented)
  }

  func testOnlyAWidgetThatShowsTheContentCounts() {
    let kind = SurfaceWidget.kind
    for (kinds, answer) in [
      ([kind], "installed"), (["PlaceholderWidget", kind, kind], "installed"),
      (["PlaceholderWidget"], "none"), ([kind.lowercased(), kind + "2", ""], "none"), ([], "none")
    ] {
      XCTAssertEqual(SurfaceStoreChannel.presence(ofKinds: .success(kinds)), answer, "\(kinds)")
    }
  }

  func testAnErrorIsNotTheAnswerThatNoWidgetIsInstalled() {
    XCTAssertEqual(
      SurfaceStoreChannel.presence(ofKinds: .failure(CocoaError(.fileReadUnknown))), "unknown")
  }
}
