// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import XCTest

@testable import Runner

/// Tests for what the widget draws and when (ios/Shared/SurfaceTimeline.swift)
/// and for the strokes of its curve (ios/Shared/CurveLine.swift).
final class SurfaceTimelineTests: XCTestCase {
  private let taken = Date(timeIntervalSince1970: 1_796_500_800)
  private let hour: TimeInterval = 3600

  private func curve(
    _ heights: [Int: Int?] = [:], partial: [Int] = [], startAt: Date? = nil,
    isApproximate: Bool = false
  ) -> SurfaceCurve {
    var points: [Int?] = Array(repeating: 100, count: SurfaceCurve.pointCount)
    for (index, height) in heights { points[index] = height }
    return SurfaceCurve(
      startAt: startAt ?? taken, points: points, partial: partial,
      isApproximate: isApproximate)
  }

  private func named(hours: Double, curve: SurfaceCurve?) -> SurfaceContent {
    .activeNamed(
      SurfaceSpan(lastTakenAt: taken, showUntil: taken.addingTimeInterval(hours * hour)),
      NamedSurface(substance: "MDMA", isEndKnown: true, curve: curve))
  }

  private func timeline(_ content: SurfaceContent, at now: Date) -> SurfaceTimeline {
    SurfaceTimeline(file: .content(content), now: now)
  }

  // MARK: What is drawn and when

  func testNothingToShowIsOneEntryUntilTheAppWritesAgain() {
    let timeline = timeline(.nothing, at: taken)
    XCTAssertEqual(timeline.entries, [.init(date: taken, content: .nothing)])
    XCTAssertNil(timeline.readAgainAt)
  }

  func testAFileThatCannotBeReadYetIsReadAgain() {
    let timeline = SurfaceTimeline(file: .unreadable, now: taken)
    XCTAssertEqual(timeline.entries, [.init(date: taken, content: .nothing)])
    XCTAssertEqual(timeline.readAgainAt, taken.addingTimeInterval(15 * 60))
  }

  func testWithoutACurveOnlyTheEndNeedsAnEntry() {
    let end = taken.addingTimeInterval(6 * hour)
    let now = taken.addingTimeInterval(hour)
    let hidden = SurfaceContent.active(SurfaceSpan(lastTakenAt: taken, showUntil: end))
    for content in [hidden, named(hours: 6, curve: nil)] {
      XCTAssertEqual(
        timeline(content, at: now).entries,
        [.init(date: now, content: content), .init(date: end, content: .nothing)])
    }
  }

  func testEndsOnTimeWithoutTheApp() {
    for hours in [0.01, 0.1, 1, 6, 48, 2400] {
      let content = named(hours: hours, curve: curve())
      let end = taken.addingTimeInterval(hours * hour)
      for now in [taken, taken.addingTimeInterval(hours * hour * 0.4), end.addingTimeInterval(-1)] {
        let entries = timeline(content, at: now).entries
        XCTAssertEqual(entries.first?.date, now)
        XCTAssertEqual(entries.last, .init(date: end, content: .nothing), "\(hours) h")
        XCTAssertTrue(entries.dropLast().allSatisfy { $0.content == content && $0.date < end })
        XCTAssertTrue(zip(entries, entries.dropFirst()).allSatisfy { $0.date < $1.date })
      }
    }
  }

  func testTheMarkerMovesInAFewSteps() {
    for (hours, count) in [(1.0, 13), (4.0, 49), (6.0, 49), (72.0, 49)] {
      let entries = timeline(named(hours: hours, curve: curve()), at: taken).entries
      XCTAssertEqual(entries.count, count, "\(hours) h")
      let steps = zip(entries, entries.dropFirst()).map { $1.date.timeIntervalSince($0.date) }
      XCTAssertGreaterThanOrEqual(steps.min() ?? 0, 299.9)
      XCTAssertEqual(steps.max() ?? 0, max(hours * hour / 48, 300), accuracy: 0.1)
    }
  }

  func testAContentPastItsEndIsNothing() {
    let content = named(hours: 6, curve: curve())
    for late in [6 * hour, 7 * hour] {
      let now = taken.addingTimeInterval(late)
      XCTAssertEqual(
        timeline(content, at: now).entries, [.init(date: now, content: .nothing)])
    }
  }

  func testAClockSetBackShowsNothingUntilTheLastDose() {
    let content = named(hours: 6, curve: curve())
    let now = taken.addingTimeInterval(-hour)
    let entries = timeline(content, at: now).entries
    XCTAssertEqual(
      Array(entries.prefix(2)),
      [.init(date: now, content: .nothing), .init(date: taken, content: content)])
    XCTAssertEqual(entries.count, 50)
  }

  func testAnEndADayAwayNeedsItsDate() {
    let span = SurfaceSpan(lastTakenAt: taken, showUntil: taken.addingTimeInterval(30 * hour))
    XCTAssertTrue(span.endNeedsDate(at: taken))
    XCTAssertTrue(span.endNeedsDate(at: taken.addingTimeInterval(6 * hour)))
    XCTAssertFalse(span.endNeedsDate(at: taken.addingTimeInterval(6 * hour + 1)))
  }

  // MARK: Reading the file

  func testAFileThatIsThereAndCannotBeReadIsUnreadable() throws {
    let container = FileManager.default.temporaryDirectory
      .appendingPathComponent("timeline-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: container) }
    XCTAssertEqual(SurfaceFile.read(in: container), .content(.nothing))
    // A directory in its place: there, and without bytes to give.
    let url = SurfaceFile.url(in: container)
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    XCTAssertEqual(SurfaceFile.read(in: container), .unreadable)
    try FileManager.default.removeItem(at: url)
    try Data("{".utf8).write(to: url)
    XCTAssertEqual(SurfaceFile.read(in: container), .content(.nothing), "damaged")
  }

  // MARK: The strokes

  /// 32 points wide, so that each point of a curve is one apart.
  private let rect = CGRect(x: 10, y: 20, width: 32, height: 100)

  func testAWholeCurveIsOneLineInsideTheRectangle() {
    let line = CurveLine(curve([0: 0, 32: 0, 5: 25]), in: rect)
    XCTAssertEqual(line.solid.map(\.count), [33])
    XCTAssertEqual(line.solid[0][0], CGPoint(x: 10, y: 120))
    XCTAssertEqual(line.solid[0][1], CGPoint(x: 11, y: 20))
    XCTAssertEqual(line.solid[0][5], CGPoint(x: 15, y: 95))
    XCTAssertEqual(line.solid[0][32], CGPoint(x: 42, y: 120))
    XCTAssertTrue(line.dashed.isEmpty && line.dots.isEmpty)
    let inset = CurveLine(curve([0: 0]), in: rect, inset: 2).solid[0]
    XCTAssertEqual(inset[0], CGPoint(x: 12, y: 118))
    XCTAssertEqual(inset[32], CGPoint(x: 40, y: 22))
  }

  func testAGapIsLeftOpenAndALonePointIsADot() {
    let line = CurveLine(curve([3: nil, 5: nil, 20: nil]), in: rect)
    let runs: [[CGFloat]] = [
      [10, 11, 12], (16...29).map { CGFloat($0) }, (31...42).map { CGFloat($0) }
    ]
    XCTAssertEqual(line.solid.map { $0.map(\.x) }, runs)
    XCTAssertEqual(line.dots, [CGPoint(x: 14, y: 20)])
  }

  func testAPartialStretchIsOneDashedLine() {
    let line = CurveLine(curve(partial: [10, 11, 12]), in: rect)
    XCTAssertEqual(line.dashed.map { $0.map(\.x) }, [[19, 20, 21, 22, 23]])
    XCTAssertEqual(line.solid.map { [$0.first?.x, $0.last?.x] }, [[10, 19], [23, 42]])
  }

  func testAnEstimateIsDottedAndNothingElse() {
    let line = CurveLine(curve([3: nil, 5: nil], partial: [10, 11], isApproximate: true), in: rect)
    XCTAssertEqual(line.dotted.map { [$0.first?.x, $0.last?.x] }, [[10, 12], [16, 42]])
    XCTAssertTrue(line.solid.isEmpty && line.dashed.isEmpty)
    XCTAssertEqual(line.dots, [CGPoint(x: 14, y: 20)])
    XCTAssertTrue(CurveLine(curve(partial: [10]), in: rect).dotted.isEmpty)
  }

  func testAnEstimateHasItsNote() {
    XCTAssertNil(CurveNote(curve()))
    XCTAssertNil(CurveNote(curve(partial: [10])))
    XCTAssertEqual(CurveNote(curve(isApproximate: true)), .estimate)
    XCTAssertEqual(CurveNote(curve(partial: [10], isApproximate: true)), .incompleteEstimate)
  }

  func testTheStrokesCanBeToldApartInTheSmallestWidget() {
    // One of the 32 segments, about 112 points wide on the smallest iPhone.
    let segment: CGFloat = 112 / 32
    let (dash, dashBreak) = (CurveStroke.dash[0], CurveStroke.dash[1])
    let dotBreak = CurveStroke.dot[1] - CurveStroke.dotWidth
    XCTAssertEqual(CurveStroke.dot[0], 0, "a dot and not a dash")
    XCTAssertGreaterThanOrEqual(dash, 2 * CurveStroke.dotWidth)
    XCTAssertGreaterThanOrEqual(dotBreak, 2)
    XCTAssertEqual(CurveStroke.dashPhase, dash, "a break first")
    XCTAssertLessThan(dashBreak, segment, "in the shortest stretch too")
    // The gap of one unknown point, next to the breaks of either line.
    XCTAssertGreaterThan(2 * segment - CurveStroke.dotWidth, 1.5 * dotBreak)
    XCTAssertGreaterThan(2 * segment, 2 * dashBreak)
    let widest = max(CurveStroke.width, CurveStroke.dotWidth, CurveStroke.pointWidth)
    XCTAssertGreaterThanOrEqual(CurveStroke.inset, widest / 2)
  }

  func testTheMarkerIsAtTheTimeAndNowhereElse() {
    let end = taken.addingTimeInterval(8 * hour)
    let curve = curve(startAt: taken)
    func marker(_ hours: Double) -> CGFloat? {
      CurveLine.markerX(of: taken.addingTimeInterval(hours * hour), on: curve, until: end, in: rect)
    }
    XCTAssertEqual(marker(0), 10)
    XCTAssertEqual(marker(2), 18)
    XCTAssertEqual(marker(8), 42)
    XCTAssertNil(marker(-0.1))
    XCTAssertNil(marker(8.1))
    XCTAssertEqual(CurveLine.markerX(of: taken, on: curve, until: end, in: rect, inset: 2), 12)
  }
}
