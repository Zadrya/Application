// SPDX-License-Identifier: GPL-3.0-or-later

import Flutter
import Foundation
import XCTest

@testable import Runner

/// Tests for `LiveActivity` (ios/Runner/LiveActivity.swift) over a stand-in for
/// ActivityKit.
@MainActor
final class LiveActivityTests: XCTestCase {
  private func activity(_ system: FakeActivities) -> LiveActivity {
    let launch = LiveActivityLaunch()
    launch.hasWaited = true
    return LiveActivity(system: system, launch: launch, pause: { system.pauses += 1 })
  }

  // MARK: look

  func testLookSaysWhatTheSystemSays() async {
    let cases: [([LiveActivityStatus.Phase], String)] = [
      ([], "nothing"), ([.gone], "nothing"), ([.onShow], "onShow"), ([.ended], "endedBySystem"),
      ([.ended, .onShow], "onShow"), ([.gone, .ended], "endedBySystem"),
      ([.unknown], "unknown"), ([.ended, .unknown], "unknown")
    ]
    for (phases, expected) in cases {
      let system = FakeActivities(phases, holding: activityBytes())
      let answer = await activity(system).look()
      XCTAssertEqual(answer, expected, "\(phases)")
      XCTAssertEqual(system.calls, [])
    }
  }

  // MARK: Not allowed

  func testNotAllowedMeansThatNothingIsLeft() async {
    let phases: [LiveActivityStatus.Phase] = [.onShow, .ended, .unknown, .gone]
    for call in ["look", "start", "update"] {
      let system = FakeActivities(phases, holding: activityBytes())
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
        let system = FakeActivities([phase], holding: activityBytes())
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
    case "start": return await activity(system).start(activityBytes())
    default: return await activity(system).update(activityBytes())
    }
  }

  // MARK: start

  func testStartsOneThatIsOutOfDateFromItsEnd() async {
    let system = FakeActivities()
    let answer = await activity(system).start(activityBytes())
    XCTAssertEqual(answer, "done")
    XCTAssertEqual(system.all, [status("new1", activityBytes())])
    XCTAssertEqual(system.staleDates, [activityEnd])
  }

  func testEndsEveryOtherOnlyOnceTheNewOneIsOnShow() async {
    let system = FakeActivities([.onShow, .ended, .gone, .unknown], holding: activityBytes())
    let answer = await activity(system).start(activityBytes(nil))
    XCTAssertEqual(answer, "done")
    XCTAssertEqual(system.calls, ["request", "end old0", "end old1", "end old3"])
    XCTAssertEqual(system.all.filter { $0.phase != .gone }, [status("new1", activityBytes(nil))])
  }

  func testARefusalEndsNoOther() async {
    let refusals: [(Error, String)] = [
      (LiveActivityRefusal.refused, "refused"), (CocoaError(.fileReadUnknown), "failed")
    ]
    for (error, expected) in refusals {
      let system = FakeActivities([.onShow], holding: activityBytes())
      system.refusal = error
      let answer = await activity(system).start(activityBytes(nil))
      XCTAssertEqual(answer, expected)
      XCTAssertEqual(system.all, [status("old0", activityBytes())])
    }
  }

  func testOneForbiddenOnlyWhenItStartsLeavesNothing() async {
    let system = FakeActivities([.onShow], holding: activityBytes())
    system.refusal = LiveActivityRefusal.notAllowed
    let answer = await activity(system).start(activityBytes())
    XCTAssertEqual(answer, "notAllowed")
    XCTAssertEqual(system.calls, ["request", "end old0"])
  }

  func testOneThatNeverAppearsIsTakenBackAndEndsNoOther() async {
    let system = FakeActivities([.onShow], holding: activityBytes())
    system.newPhase = .ended
    let answer = await activity(system).start(activityBytes(nil))
    XCTAssertEqual(answer, "failed")
    XCTAssertEqual(system.calls, ["request", "end new1"])
  }

  func testAnOtherThatStaysIsNoSuccess() async {
    let system = FakeActivities([.onShow], holding: activityBytes())
    system.staying = ["old0"]
    let answer = await activity(system).start(activityBytes(nil))
    XCTAssertEqual(answer, "failed")
  }

  // MARK: update

  func testChangesOneOfAnEarlierProcess() async {
    let system = FakeActivities([.gone, .ended, .onShow], holding: activityBytes())
    let later = activityStart + 3600
    let answer = await activity(system).update(activityBytes(nil, taken: later))
    XCTAssertEqual(answer, "done")
    XCTAssertEqual(system.calls, ["update old2", "end old1"])
    XCTAssertEqual(
      system.all.filter { $0.phase != .gone }, [status("old2", activityBytes(nil, taken: later))])
    XCTAssertEqual(system.staleDates, [activityEnd.addingTimeInterval(3600)])
  }

  func testLeavesOnlyOneOfSeveral() async {
    let system = FakeActivities([.onShow, .onShow, .unknown], holding: activityBytes())
    let answer = await activity(system).update(activityBytes(nil))
    XCTAssertEqual(answer, "done")
    XCTAssertEqual(system.all.filter { $0.phase != .gone }, [status("old0", activityBytes(nil))])

    let stubborn = FakeActivities([.onShow, .onShow], holding: activityBytes())
    stubborn.staying = ["old1"]
    let failed = await activity(stubborn).update(activityBytes(nil))
    XCTAssertEqual(failed, "failed", "the other may have a name")
  }

  func testNoneOnShowIsGone() async {
    for phases in [[], [.ended], [.gone]] as [[LiveActivityStatus.Phase]] {
      let system = FakeActivities(phases, holding: activityBytes())
      let answer = await activity(system).update(activityBytes())
      XCTAssertEqual(answer, "gone")
      XCTAssertEqual(system.calls, [])
    }
  }

  func testAChangeThatDoesNotShowIsNoSuccess() async {
    let system = FakeActivities([.onShow], holding: activityBytes())
    system.ignoresUpdates = true
    let answer = await activity(system).update(activityBytes(nil))
    XCTAssertEqual(answer, "failed")
    XCTAssertEqual(system.pauses, LiveActivity.looks)
  }

  func testOneThatGoesDuringTheChangeIsGone() async {
    for phase in [LiveActivityStatus.Phase.gone, .ended] {
      let system = FakeActivities([.onShow], holding: activityBytes())
      system.phaseAfterUpdate = phase
      let answer = await activity(system).update(activityBytes(nil))
      XCTAssertEqual(answer, "gone")
    }
  }

  func testAContentThatCannotBeShownIsNeverGiven() async {
    let long = String(repeating: "x", count: 61)
    for wrong in [Data(), Data("{}".utf8), LiveState.nothing.bytes, activityBytes(long)] {
      let system = FakeActivities([.onShow], holding: activityBytes())
      let started = await activity(system).start(wrong)
      let updated = await activity(system).update(wrong)
      XCTAssertEqual([started, updated], ["failed", "failed"])
      XCTAssertEqual(system.calls, [])
    }
  }

  // MARK: end

  func testEndsEveryOne() async {
    let system = FakeActivities(
      [.onShow, .ended, .gone, .unknown, .onShow], holding: activityBytes())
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
    let system = FakeActivities([.onShow], holding: activityBytes())
    system.looksUntilGone = 3
    let answer = await activity(system).end()
    XCTAssertEqual(answer, "done")
    XCTAssertGreaterThan(system.pauses, 0)
  }

  func testOneThatStaysIsNeverCalledEnded() async {
    for phase in [LiveActivityStatus.Phase.onShow, .ended, .unknown] {
      let system = FakeActivities([phase], holding: activityBytes())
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
    let content = FlutterStandardTypedData(bytes: activityBytes())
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

  private func status(_ id: String, _ bytes: Data) -> LiveActivityStatus {
    LiveActivityStatus(id: id, phase: .onShow, state: LiveState(bytes: bytes))
  }
}

/// Tests for the first call of a process, and for what one leaves behind.
@MainActor
final class LiveActivityLaunchTests: XCTestCase {
  private let launch = LiveActivityLaunch()

  private func activity(_ system: FakeActivities) -> LiveActivity {
    LiveActivity(system: system, launch: launch, pause: { system.pauses += 1 })
  }

  func testTheFirstCallWaitsForOneThatTheSystemListsLate() async {
    let system = FakeActivities([.onShow], holding: activityBytes())
    system.pausesUntilListed = LiveActivity.looksAtLaunch
    let answer = await activity(system).end()
    XCTAssertEqual(answer, "done")
    XCTAssertEqual(system.calls, ["end old0"])
  }

  func testOnlyTheFirstCallWaitsAndOnlyWhileThereIsNone() async {
    let empty = FakeActivities()
    for _ in 0..<2 {
      let answer = await activity(empty).look()
      XCTAssertEqual(answer, "nothing")
      XCTAssertEqual(empty.pauses, LiveActivity.looksAtLaunch)
    }
    let system = FakeActivities([.onShow], holding: activityBytes())
    let other = LiveActivity(
      system: system, launch: LiveActivityLaunch(), pause: { system.pauses += 1 })
    let answer = await other.look()
    XCTAssertEqual(answer, "onShow")
    XCTAssertEqual(system.pauses, 0)
  }

  func testALookNeverTakesLongerThanItsTwoWaits() async {
    let system = FakeActivities([.onShow], holding: activityBytes())
    system.areAllowed = false
    system.staying = ["old0"]
    system.pausesUntilListed = LiveActivity.looksAtLaunch
    let answer = await activity(system).look()
    XCTAssertEqual(answer, "onShow")
    XCTAssertEqual(system.pauses, LiveActivity.looksAtLaunch + LiveActivity.looksWithinLook)
  }

  func testOneThatIsEndedKeepsNoName() async {
    let system = FakeActivities([.onShow, .ended, .unknown], holding: activityBytes())
    _ = await activity(system).end()
    XCTAssertEqual(system.all.map(\.phase), [.gone, .gone, .gone])
    XCTAssertEqual(system.all.map(\.state), [.nothing, .nothing, .nothing])
    XCTAssertEqual(LiveState.nothing.content, .nothing)
  }
}

/// Tests for what is drawn of its state (ios/Shared/LiveActivityContent.swift).
final class LiveActivityContentTests: XCTestCase {
  func testDrawsNothingOfOneThatIsOutOfDate() {
    let state = LiveState(bytes: activityBytes())
    let taken = Date(timeIntervalSince1970: activityStart)
    XCTAssertNotEqual(state.content, .nothing)
    XCTAssertEqual(state.content(isStale: false, at: taken), state.content)
    XCTAssertEqual(
      state.content(isStale: false, at: activityEnd.addingTimeInterval(-1)), state.content)
    // The system may say it late, and the clock may be set back.
    XCTAssertEqual(state.content(isStale: false, at: activityEnd), .nothing)
    XCTAssertEqual(state.content(isStale: false, at: taken.addingTimeInterval(-1)), .nothing)
    XCTAssertEqual(state.content(isStale: true, at: taken), .nothing)
  }

  func testTheFixedPartHasNothingAndTheLargestStateFits() throws {
    XCTAssertEqual(try JSONEncoder().encode(ActiveExperienceAttributes()), Data("{}".utf8))

    // The largest the Dart codec writes: its test keeps it under 1024 bytes.
    let largest = LiveState(bytes: Data(repeating: 0x61, count: 1024))
    XCTAssertTrue(largest.fits)
    XCTAssertFalse(LiveState(bytes: Data(repeating: 0x61, count: 3072)).fits)
    let decoded = try JSONDecoder().decode(LiveState.self, from: JSONEncoder().encode(largest))
    XCTAssertEqual(decoded, largest)
    XCTAssertFalse("\(LiveState(bytes: activityBytes()))".contains("Caffeine"))
  }
}

/// Test with ActivityKit itself.
@MainActor
final class LiveActivitySystemTests: XCTestCase {
  /// Skipped where the system starts none for the tests, which fails the job
  /// and says why (tool/ios-native-test.sh).
  func testTheSystemStartsChangesAndEndsOne() async throws {
    try await betweenCallsOfTheApp {
      let activity = LiveActivity(system: SystemLiveActivities())
      let now = Date().timeIntervalSince1970 - 60
      let cleared = await activity.end()
      XCTAssertEqual(cleared, "done")
      let started = await activity.start(activityBytes(taken: now))
      if ["notAllowed", "refused"].contains(started) {
        throw XCTSkip("the system starts no Live Activity here: \(started)")
      }
      var answers = [started, await activity.look()]
      answers.append(await activity.update(activityBytes(nil, taken: now)))
      answers.append(await activity.look())
      answers.append(await activity.start(activityBytes(taken: now)))
      let count = SystemLiveActivities().all.filter { $0.phase != .gone }.count
      answers.append(await activity.end())
      answers.append(await activity.look())
      XCTAssertEqual(answers, ["done", "onShow", "done", "onShow", "done", "done", "nothing"])
      XCTAssertEqual(count, 1)
    }
  }

  /// The app that hosts the tests runs too, and without a journal it ends what
  /// is on show (docs/adr/0062-live-display.md). In the queue of its channel,
  /// its calls come before or after `work`, never within it.
  private func betweenCallsOfTheApp(
    _ work: @escaping @MainActor () async throws -> Void
  ) async throws {
    try await withCheckedThrowingContinuation { (isOver: CheckedContinuation<Void, Error>) in
      LiveActivityChannel.calls.add {
        do {
          try await work()
          isOver.resume()
        } catch {
          isOver.resume(throwing: error)
        }
      }
    }
  }
}
