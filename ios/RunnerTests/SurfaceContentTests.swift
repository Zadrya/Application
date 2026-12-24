// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import XCTest

@testable import Runner

/// Reads the vectors that the Dart tests read too, so that the app and its
/// widgets agree on every byte (docs/adr/0053-content-of-surfaces-outside-the-app.md).
/// The simulator reads them from the checkout, so tool/ios-needed.sh names their
/// path.
final class SurfaceContentTests: XCTestCase {
  private typealias Fields = [String: Any]

  private func vectors(_ key: String) throws -> [Fields] {
    let file = URL(fileURLWithPath: #filePath)
      .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
      .appendingPathComponent("test/fixtures/surfaces/surface_content_file.json")
    let bytes = try XCTUnwrap(FileManager.default.contents(atPath: file.path), file.path)
    let fixture = try XCTUnwrap(JSONSerialization.jsonObject(with: bytes) as? Fields)
    return try XCTUnwrap(fixture[key] as? [Fields])
  }

  /// `leadingBytes` come before the text: `JSONSerialization` drops a byte
  /// order mark at the start of a string.
  private func content(_ vector: Fields) throws -> SurfaceContent {
    let leading = try vector["leadingBytes"].map { try XCTUnwrap($0 as? [Int]) } ?? []
    let text = try XCTUnwrap(vector["file"] as? String)
    return SurfaceContent(bytes: Data(leading.map(UInt8.init) + Array(text.utf8)))
  }

  private func instant(_ value: Any?) throws -> Date {
    let format = ISO8601DateFormatter()
    format.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    return try XCTUnwrap(format.date(from: try XCTUnwrap(value as? String)))
  }

  /// The content that a vector expects.
  private func expected(_ fields: Fields) throws -> SurfaceContent {
    if fields["state"] as? String == "none" { return .nothing }
    let span = SurfaceSpan(
      lastTakenAt: try instant(fields["lastTakenAt"]), showUntil: try instant(fields["showUntil"]))
    if fields["state"] as? String == "active" { return .active(span) }
    return .activeNamed(
      span,
      NamedSurface(
        substance: try XCTUnwrap(fields["substance"] as? String),
        isEndKnown: try XCTUnwrap(fields["isEndKnown"] as? Bool),
        curve: try (fields["curve"] as? Fields).map { curve in
          SurfaceCurve(
            startAt: try instant(curve["startAt"]),
            points: try XCTUnwrap(curve["points"] as? [Any]).map { $0 as? Int },
            partial: try XCTUnwrap(curve["partial"] as? [Int]),
            isApproximate: try XCTUnwrap(curve["isApproximate"] as? Bool))
        }))
  }

  func testReadsWhatTheAppWrites() throws {
    let valid = try vectors("valid")
    XCTAssertGreaterThanOrEqual(valid.count, 8)
    for vector in valid {
      let fields = try XCTUnwrap(vector["expect"] as? Fields)
      XCTAssertEqual(try content(vector), try expected(fields), "\(vector["name"] ?? "")")
    }
  }

  func testDrawsTheLineOfEveryCurve() throws {
    var curves = 0
    for vector in try vectors("valid") {
      guard case .activeNamed(_, let named) = try self.content(vector), let curve = named.curve
      else { continue }
      curves += 1
      let line: [String: [Int]] = [
        "solid": curve.segments.filter { !$0.isDashed }.map(\.start),
        "dashed": curve.segments.filter(\.isDashed).map(\.start),
        "dots": curve.dots
      ]
      XCTAssertEqual(line, vector["line"] as? [String: [Int]], "\(vector["name"] ?? "")")
    }
    XCTAssertGreaterThanOrEqual(curves, 4)
  }

  func testShowsItOnlyFromTheLastDoseToItsEnd() throws {
    for vector in try vectors("valid") {
      let content = try self.content(vector)
      for draw in try XCTUnwrap(vector["draw"] as? [Fields]) {
        let shows = try XCTUnwrap(draw["shows"] as? Bool)
        XCTAssertEqual(
          content.visible(at: try instant(draw["now"])), shows ? content : .nothing,
          "\(vector["name"] ?? "") at \(draw["now"] ?? "")")
      }
    }
  }

  func testAnythingElseIsNothingToShow() throws {
    let refused = try vectors("refused")
    XCTAssertGreaterThanOrEqual(refused.count, 58)
    for vector in refused {
      XCTAssertEqual(try content(vector), .nothing, "\(vector["name"] ?? "")")
    }
    XCTAssertEqual(SurfaceContent(bytes: Data([0x7B, 0xFF, 0x7D])), .nothing)
  }
}
