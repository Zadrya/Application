// SPDX-License-Identifier: GPL-3.0-or-later

import Flutter
import Foundation
import XCTest

@testable import Runner

private typealias State = ActiveExperienceAttributes.ContentState

private let start: TimeInterval = 1_796_500_800
private let end = Date(timeIntervalSince1970: start + 6 * 3600)

/// The content of a file with one dose, `taken` then.
private func bytes(_ substance: String? = "Caffeine", taken: TimeInterval = start) -> Data {
  let taken = Int(taken) * 1000
  let times = #""lastTakenAt":\#(taken),"showUntil":\#(taken + 6 * 3_600_000)"#
  guard let substance else { return Data(#"{"version":1,"state":"active",\#(times)}"#.utf8) }
  return Data(
    #"{"version":1,"state":"activeNamed",\#(times),"substance":"\#(substance)","isEndKnown":true}"#
      .utf8)
}

/// Tests for `LiveActivity` (ios/Runner/LiveActivity.swift) over a stand-in for
/// ActivityKit, and once over the real one.
@MainActor
final class LiveActivityTests: XCTestCase {
  private func activity(_ system: FakeActivities) -> LiveActivity {
    LiveActivity(system: system, pause: { system.pauses += 1 })
  }

  // MARK: look

  func testLookSaysWhatTheSystemSays() async {
    let cases: [([LiveActivityStatus.Phase], String)] = [
      ([], "nothing"), ([.gone], "nothing"), ([.onShow], "onShow"), ([.ended], "endedBySystem"),
      ([.ended, .onShow], "onShow"), ([.gone, .ended], "endedBySystem"),
      ([.unknown], "unknown"), ([.ended, .unknown], "unknown")
    ]
    for (phases, expected) in cases {
      let system = FakeActivities(phases, holding: bytes())
      let answer = await activity(system).look()
      XCTAssertEqual(answer, expected, "\(phases)")
      XCTAssertEqual(system.calls, [])
    }
  }

  // MARK: Not allowed

  func testNotAllowedMeansThatNothingIsLeft() async {
    let phases: [LiveActivityStatus.Phase] = [.onShow, .ended, .unknown, .gone]
    for call in ["look", "start", "update"] {
      let system = FakeActivities(phases, holding: bytes())
      system.areAllowed = false
      let answer = await self.answer(call, system)
      XCTAssertEqual(answer, "notAllowed", call)
      XCTAssertEqual(system.calls, ["end old0", "end old1", "end old2"], call)
      XCTAssertTrue(system.all.allSatisfy { $0.phase == .gone }, call)
    }
  }

  func testOneThatStaysIsNeverHiddenBehindNotAllowed() async {
    let expected: [(LiveActivityStatus.Phase, String)] = [
      (.onShow, "onShow"), (.ended, "endedBySystem"), (.unknown, "unknown")
    ]
    for (phase, seen) in expected {
      for call in ["look", "start", "update"] {
        let system = FakeActivities([phase], holding: bytes())
        system.areAllowed = false
        system.staying = ["old0"]
        let answer = await self.answer(call, system)
        XCTAssertEqual(answer, call == "look" ? seen : "failed", call)
      }
    }
  }

  private func answer(_ call: String, _ system: FakeActivities) async -> String {
    switch call {
    case "look": return await activity(system).look()
    case "start": return await activity(system).start(bytes())
    default: return await activity(system).update(bytes())
    }
  }

  // MARK: start

  func testStartsOneThatIsOutOfDateFromItsEnd() async {
    let system = FakeActivities()
    let answer = await activity(system).start(bytes())
    XCTAssertEqual(answer, "done")
    XCTAssertEqual(system.all, [status("new1", bytes())])
    XCTAssertEqual(system.staleDates, [end])
  }

  func testEndsEveryOtherOnlyOnceTheNewOneIsOnShow() async {
    let system = FakeActivities([.onShow, .ended, .gone, .unknown], holding: bytes())
    let answer = await activity(system).start(bytes(nil))
    XCTAssertEqual(answer, "done")
    XCTAssertEqual(system.calls, ["request", "end old0", "end old1", "end old3"])
    XCTAssertEqual(system.all.filter { $0.phase != .gone }, [status("new1", bytes(nil))])
  }

  func testARefusalEndsNoOther() async {
    let refusals: [(Error, String)] = [
      (LiveActivityRefusal.refused, "refused"), (CocoaError(.fileReadUnknown), "failed")
    ]
    for (error, expected) in refusals {
      let system = FakeActivities([.onShow], holding: bytes())
      system.refusal = error
      let answer = await activity(system).start(bytes(nil))
      XCTAssertEqual(answer, expected)
      XCTAssertEqual(system.all, [status("old0", bytes())])
    }
  }

  func testOneForbiddenOnlyWhenItStartsLeavesNothing() async {
    let system = FakeActivities([.onShow], holding: bytes())
    system.refusal = LiveActivityRefusal.notAllowed
    let answer = await activity(system).start(bytes())
    XCTAssertEqual(answer, "notAllowed")
    XCTAssertEqual(system.calls, ["request", "end old0"])
  }

  func testOneThatNeverAppearsIsTakenBackAndEndsNoOther() async {
    let system = FakeActivities([.onShow], holding: bytes())
    system.newPhase = .ended
    let answer = await activity(system).start(bytes(nil))
    XCTAssertEqual(answer, "failed")
    XCTAssertEqual(system.calls, ["request", "end new1"])
  }

  func testAnOtherThatStaysIsNoSuccess() async {
    let system = FakeActivities([.onShow], holding: bytes())
    system.staying = ["old0"]
    let answer = await activity(system).start(bytes(nil))
    XCTAssertEqual(answer, "failed")
  }

  // MARK: update

  func testChangesOneOfAnEarlierProcess() async {
    let system = FakeActivities([.gone, .ended, .onShow], holding: bytes())
    let later = start + 3600
    let answer = await activity(system).update(bytes(nil, taken: later))
    XCTAssertEqual(answer, "done")
    XCTAssertEqual(system.calls, ["update old2", "end old1"])
    XCTAssertEqual(
      system.all.filter { $0.phase != .gone }, [status("old2", bytes(nil, taken: later))])
    XCTAssertEqual(system.staleDates, [end.addingTimeInterval(3600)])
  }

  func testLeavesOnlyOneOfSeveral() async {
    let system = FakeActivities([.onShow, .onShow, .unknown], holding: bytes())
    let answer = await activity(system).update(bytes(nil))
    XCTAssertEqual(answer, "done")
    XCTAssertEqual(system.all.filter { $0.phase != .gone }, [status("old0", bytes(nil))])

    let stubborn = FakeActivities([.onShow, .onShow], holding: bytes())
    stubborn.staying = ["old1"]
    let failed = await activity(stubborn).update(bytes(nil))
    XCTAssertEqual(failed, "failed", "the other may have a name")
  }

  func testNoneOnShowIsGone() async {
    for phases in [[], [.ended], [.gone]] as [[LiveActivityStatus.Phase]] {
      let system = FakeActivities(phases, holding: bytes())
      let answer = await activity(system).update(bytes())
      XCTAssertEqual(answer, "gone")
      XCTAssertEqual(system.calls, [])
    }
  }

  func testAChangeThatDoesNotShowIsNoSuccess() async {
    let system = FakeActivities([.onShow], holding: bytes())
    system.ignoresUpdates = true
    let answer = await activity(system).update(bytes(nil))
    XCTAssertEqual(answer, "failed")
    XCTAssertEqual(system.pauses, LiveActivity.looks)
  }

  func testOneThatGoesDuringTheChangeIsGone() async {
    for phase in [LiveActivityStatus.Phase.gone, .ended] {
      let system = FakeActivities([.onShow], holding: bytes())
      system.phaseAfterUpdate = phase
      let answer = await activity(system).update(bytes(nil))
      XCTAssertEqual(answer, "gone")
    }
  }

  func testAContentThatCannotBeShownIsNeverGiven() async {
    let long = String(repeating: "x", count: 61)
    for wrong in [Data(), Data("{}".utf8), Data(#"{"version":1,"state":"none"}"#.utf8), bytes(long)] {
      let system = FakeActivities([.onShow], holding: bytes())
      let started = await activity(system).start(wrong)
      let updated = await activity(system).update(wrong)
      XCTAssertEqual([started, updated], ["failed", "failed"])
      XCTAssertEqual(system.calls, [])
    }
  }

  // MARK: end

  func testEndsEveryOne() async {
    let system = FakeActivities([.onShow, .ended, .gone, .unknown, .onShow], holding: bytes())
    // Also when the user has forbidden them since.
    system.areAllowed = false
    let answer = await activity(system).end()
    XCTAssertEqual(answer, "done")
    XCTAssertEqual(system.calls, ["end old0", "end old1", "end old3", "end old4"])
    XCTAssertTrue(system.all.allSatisfy { $0.phase == .gone })
    XCTAssertEqual(system.pauses, 0)
  }

  func testNoneToEndIsDone() async {
    let answer = await activity(FakeActivities()).end()
    XCTAssertEqual(answer, "done")
  }

  func testWaitsUntilTheSystemTookItOff() async {
    let system = FakeActivities([.onShow], holding: bytes())
    system.looksUntilGone = 3
    let answer = await activity(system).end()
    XCTAssertEqual(answer, "done")
    XCTAssertGreaterThan(system.pauses, 0)
  }

  func testOneThatStaysIsNeverCalledEnded() async {
    for phase in [LiveActivityStatus.Phase.onShow, .ended, .unknown] {
      let system = FakeActivities([phase], holding: bytes())
      system.staying = ["old0"]
      let answer = await activity(system).end()
      XCTAssertEqual(answer, "failed")
      XCTAssertEqual(system.pauses, LiveActivity.looks)
    }
  }

  // MARK: The channel

  func testTheChannelAnswersWithNames() async throws {
    let system = FakeActivities()
    func answer(_ method: String, _ arguments: Any? = nil) async -> Any {
      await LiveActivityChannel.respond(
        to: FlutterMethodCall(methodName: method, arguments: arguments), with: activity(system))
    }
    let content = FlutterStandardTypedData(bytes: bytes())
    var answers: [String?] = []
    for (method, arguments) in [
      ("look", nil), ("update", content), ("start", content), ("look", nil), ("update", content),
      ("end", nil), ("look", nil)
    ] as [(String, Any?)] {
      answers.append(await answer(method, arguments) as? String)
    }
    XCTAssertEqual(answers, ["nothing", "gone", "done", "onShow", "done", "done", "nothing"])
    let wrong: [(String, Any?)] = [("start", nil), ("update", "text"), ("other", nil)]
    for (method, arguments) in wrong {
      let refused = await answer(method, arguments) as? NSObject
      XCTAssertTrue(refused === FlutterMethodNotImplemented, method)
    }
  }

  func testACallWaitsForTheOneBeforeIt() async {
    let calls = CallsInOrder()
    var order: [String] = []
    let isOver = expectation(description: "both ran")
    calls.add {
      order.append("start")
      for _ in 0..<5 { await Task.yield() }
      order.append("started")
    }
    calls.add {
      order.append("end")
      isOver.fulfill()
    }
    await fulfillment(of: [isOver], timeout: 5)
    XCTAssertEqual(order, ["start", "started", "end"])
  }

  // MARK: ActivityKit

  /// Skipped, and so not counted, where the system starts none for the tests.
  func testTheSystemStartsChangesAndEndsOne() async throws {
    let activity = LiveActivity(system: SystemLiveActivities())
    let now = Date().timeIntervalSince1970 - 60
    let cleared = await activity.end()
    XCTAssertEqual(cleared, "done")
    let started = await activity.start(bytes(taken: now))
    if ["notAllowed", "refused"].contains(started) {
      throw XCTSkip("the system starts no Live Activity here: \(started)")
    }
    var answers = [started, await activity.look()]
    answers.append(await activity.update(bytes(nil, taken: now)))
    answers.append(await activity.look())
    answers.append(await activity.start(bytes(taken: now)))
    let count = SystemLiveActivities().all.filter { $0.phase != .gone }.count
    answers.append(await activity.end())
    answers.append(await activity.look())
    XCTAssertEqual(answers, ["done", "onShow", "done", "onShow", "done", "done", "nothing"])
    XCTAssertEqual(count, 1)
  }

  private func status(_ id: String, _ bytes: Data) -> LiveActivityStatus {
    LiveActivityStatus(id: id, phase: .onShow, state: State(bytes: bytes))
  }
}

/// Tests for what is drawn of its state (ios/Shared/LiveActivityContent.swift).
final class LiveActivityContentTests: XCTestCase {
  func testDrawsNothingOfOneThatIsOutOfDate() {
    let state = State(bytes: bytes())
    let taken = Date(timeIntervalSince1970: start)
    XCTAssertNotEqual(state.content, .nothing)
    XCTAssertEqual(state.content(isStale: false, at: taken), state.content)
    XCTAssertEqual(state.content(isStale: false, at: end.addingTimeInterval(-1)), state.content)
    // The system may say it late, and the clock may be set back.
    XCTAssertEqual(state.content(isStale: false, at: end), .nothing)
    XCTAssertEqual(state.content(isStale: false, at: taken.addingTimeInterval(-1)), .nothing)
    XCTAssertEqual(state.content(isStale: true, at: taken), .nothing)
  }

  func testTheFixedPartHasNothingAndTheLargestStateFits() throws {
    XCTAssertEqual(try JSONEncoder().encode(ActiveExperienceAttributes()), Data("{}".utf8))

    // The largest the Dart codec writes: its test keeps it under 1024 bytes.
    let largest = State(bytes: Data(repeating: 0x61, count: 1024))
    XCTAssertTrue(largest.fits)
    XCTAssertFalse(State(bytes: Data(repeating: 0x61, count: 3072)).fits)
    let decoded = try JSONDecoder().decode(State.self, from: JSONEncoder().encode(largest))
    XCTAssertEqual(decoded, largest)
    XCTAssertFalse("\(State(bytes: bytes()))".contains("Caffeine"))
  }
}

/// ActivityKit in memory, with the Live Activities `old0`, `old1` and so on of
/// an earlier process.
@MainActor
private final class FakeActivities: LiveActivities {
  var areAllowed = true
  /// Thrown instead of starting one.
  var refusal: Error?
  var newPhase = LiveActivityStatus.Phase.onShow
  var phaseAfterUpdate = LiveActivityStatus.Phase.onShow
  var ignoresUpdates = false
  /// The ones that no call takes off the screen.
  var staying: Set<String> = []
  /// How many looks still see one that was ended.
  var looksUntilGone = 0

  private(set) var calls: [String] = []
  private(set) var staleDates: [Date] = []
  var pauses = 0

  private var shown: [LiveActivityStatus] = []
  private var ending: Set<String> = []

  init(_ phases: [LiveActivityStatus.Phase] = [], holding bytes: Data = Data()) {
    shown = phases.enumerated().map {
      LiveActivityStatus(id: "old\($0.offset)", phase: $0.element, state: State(bytes: bytes))
    }
  }

  var all: [LiveActivityStatus] {
    if !ending.isEmpty {
      if looksUntilGone == 0 {
        for id in ending { change(id, phase: .gone) }
        ending = []
      } else {
        looksUntilGone -= 1
      }
    }
    return shown
  }

  func request(_ state: State, staleDate: Date) throws -> String {
    calls.append("request")
    if let refusal { throw refusal }
    staleDates.append(staleDate)
    let id = "new\(calls.filter { $0 == "request" }.count)"
    shown.append(LiveActivityStatus(id: id, phase: newPhase, state: state))
    return id
  }

  func update(_ id: String, to state: State, staleDate: Date) async {
    calls.append("update \(id)")
    guard !ignoresUpdates else { return }
    staleDates.append(staleDate)
    change(id, phase: phaseAfterUpdate, state: state)
  }

  func end(_ id: String) async {
    calls.append("end \(id)")
    if !staying.contains(id) { ending.insert(id) }
  }

  private func change(_ id: String, phase: LiveActivityStatus.Phase, state: State? = nil) {
    shown = shown.map {
      $0.id == id ? LiveActivityStatus(id: id, phase: phase, state: state ?? $0.state) : $0
    }
  }
}
