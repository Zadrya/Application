// SPDX-License-Identifier: GPL-3.0-or-later

import ActivityKit
import Flutter
import Foundation

/// One Live Activity of the app, also one that an earlier process started.
struct LiveActivityStatus: Equatable {
  enum Phase {
    /// Also when its content is out of date.
    case onShow
    /// It does not change any more, and may still be on the Lock Screen. The
    /// app only ends one by taking it off, so it is not the app that did this.
    case ended
    /// Off the screen.
    case gone
    /// Something this version of the app does not know.
    case unknown
  }

  let id: String
  let phase: Phase
  let state: ActiveExperienceAttributes.ContentState
}

/// Why the system did not start one. Never its own text.
enum LiveActivityRefusal: Error {
  case notAllowed, refused
}

/// What `LiveActivity` needs of ActivityKit; the tests have their own.
@MainActor
protocol LiveActivities {
  /// Whether the user lets the app show Live Activities.
  var areAllowed: Bool { get }
  var all: [LiveActivityStatus] { get }
  /// Starts one and gives its id.
  func request(_ state: ActiveExperienceAttributes.ContentState, staleDate: Date) throws -> String
  func update(
    _ id: String, to state: ActiveExperienceAttributes.ContentState, staleDate: Date) async
  /// Ends one, whose last content is `state`, and takes it off the screen at
  /// once.
  func end(_ id: String, with state: ActiveExperienceAttributes.ContentState) async
}

/// Whether this process has waited for the system to list the Live Activities
/// of an earlier one.
@MainActor
final class LiveActivityLaunch {
  static let current = LiveActivityLaunch()
  var hasWaited = false
}

/// The iOS side of `LiveDisplayPort`
/// (lib/features/surfaces/data/live_display_port.dart), which says what each
/// call demands. An answer is the name of a `LiveDisplayState` or a
/// `LiveDisplayResult`.
@MainActor
struct LiveActivity {
  let system: LiveActivities
  var launch = LiveActivityLaunch.current
  /// Waits a moment before the system is looked at again.
  var pause: () async -> Void = {
    try? await Task.sleep(nanoseconds: UInt64(LiveActivity.pauseMilliseconds) * 1_000_000)
  }

  nonisolated static let pauseMilliseconds = 100
  /// How often the system is looked at, to see that it did what it was told:
  /// for two seconds.
  nonisolated static let looks = 20
  /// The same within `look`, for which the Dart side waits only two seconds in
  /// all (`LiveDisplayController.lookLimit`). With `looksAtLaunch` it takes
  /// half of that; test/features/surfaces/data/live_activity_channel_test.dart
  /// checks it.
  nonisolated static let looksWithinLook = 6
  /// How often the first call of a process looks for one, while there is none.
  nonisolated static let looksAtLaunch = 4

  private var present: [LiveActivityStatus] { system.all.filter { $0.phase != .gone } }

  /// Apple does not say that the list is complete as soon as a process starts.
  /// A wipe that is finished then must not take an empty one for "all is gone".
  private func waitAtLaunch() async {
    if launch.hasWaited { return }
    launch.hasWaited = true
    _ = await sees(within: Self.looksAtLaunch) { !$0.isEmpty }
  }

  /// ActivityKit does not tell whether the user or the system took one off, so
  /// that is `nothing`: the Dart side knows how long it lived.
  func look() async -> String {
    await waitAtLaunch()
    if !system.areAllowed, await remove(present.map(\.id), within: Self.looksWithinLook) {
      return "notAllowed"
    }
    let phases = present.map(\.phase)
    if phases.contains(.onShow) { return "onShow" }
    if phases.contains(.unknown) { return "unknown" }
    return phases.isEmpty ? "nothing" : "endedBySystem"
  }

  /// The answer when the user lets the app show none. `notAllowed` says that
  /// nothing is on the screen either: the Dart side ends nothing after it.
  private func forbidden() async -> String {
    await remove(present.map(\.id)) ? "notAllowed" : "failed"
  }

  func start(_ bytes: Data) async -> String {
    let state = ActiveExperienceAttributes.ContentState(bytes: bytes)
    guard let end = state.content.span?.showUntil, state.fits else { return "failed" }
    await waitAtLaunch()
    guard system.areAllowed else { return await forbidden() }
    let others = present.map(\.id)
    let id: String
    do {
      id = try system.request(state, staleDate: end)
    } catch {
      switch error as? LiveActivityRefusal {
      case .notAllowed: return await forbidden()
      case .refused: return "refused"
      case nil: return "failed"
      }
    }
    guard await holds(id, state) else {
      _ = await remove([id])
      return "failed"
    }
    return await remove(others) ? "done" : "failed"
  }

  func update(_ bytes: Data) async -> String {
    let state = ActiveExperienceAttributes.ContentState(bytes: bytes)
    guard let end = state.content.span?.showUntil, state.fits else { return "failed" }
    await waitAtLaunch()
    guard system.areAllowed else { return await forbidden() }
    // ActivityKit does not say that a change came too late.
    guard let id = present.first(where: { $0.phase == .onShow })?.id else { return "gone" }
    await system.update(id, to: state, staleDate: end)
    let isShown = await holds(id, state)
    // Whatever came of it: an earlier process can have left more than one.
    let areOthersGone = await remove(present.map(\.id).filter { $0 != id })
    if isShown { return areOthersGone ? "done" : "failed" }
    return present.contains { $0.id == id && $0.phase != .ended } ? "failed" : "gone"
  }

  func end() async -> String {
    await waitAtLaunch()
    return await remove(present.map(\.id)) ? "done" : "failed"
  }

  /// Takes these off the screen, and says whether the system has none of them
  /// any more. Their last content is neutral: it is all that the system still
  /// has to keep, and to draw if it leaves one there.
  private func remove(_ ids: [String], within looks: Int = Self.looks) async -> Bool {
    for id in ids { await system.end(id, with: .nothing) }
    return await sees(within: looks) { !$0.contains { ids.contains($0.id) } }
  }

  /// Whether the system shows `state` in the one with this `id`.
  private func holds(_ id: String, _ state: ActiveExperienceAttributes.ContentState) async -> Bool {
    await sees { $0.contains { $0.id == id && $0.phase == .onShow && $0.state == state } }
  }

  private func sees(
    within looks: Int = Self.looks, _ isRight: ([LiveActivityStatus]) -> Bool
  ) async -> Bool {
    for _ in 0..<looks {
      if isRight(present) { return true }
      await pause()
    }
    return isRight(present)
  }
}

/// ActivityKit itself.
struct SystemLiveActivities: LiveActivities {
  private typealias Shown = Activity<ActiveExperienceAttributes>

  var areAllowed: Bool { ActivityAuthorizationInfo().areActivitiesEnabled }

  var all: [LiveActivityStatus] {
    Shown.activities.map {
      LiveActivityStatus(
        id: $0.id, phase: Self.phase(of: $0.activityState), state: $0.content.state)
    }
  }

  func request(_ state: ActiveExperienceAttributes.ContentState, staleDate: Date) throws -> String {
    do {
      return try Shown.request(
        attributes: ActiveExperienceAttributes(),
        content: ActivityContent(state: state, staleDate: staleDate), pushType: nil
      ).id
    } catch let error as ActivityAuthorizationError {
      if case .denied = error { throw LiveActivityRefusal.notAllowed }
      throw LiveActivityRefusal.refused
    }
  }

  /// Without an alert, so without a sound.
  func update(
    _ id: String, to state: ActiveExperienceAttributes.ContentState, staleDate: Date
  ) async {
    for activity in Shown.activities where activity.id == id {
      await activity.update(ActivityContent(state: state, staleDate: staleDate))
    }
  }

  func end(_ id: String, with state: ActiveExperienceAttributes.ContentState) async {
    for activity in Shown.activities where activity.id == id {
      await activity.end(
        ActivityContent(state: state, staleDate: nil), dismissalPolicy: .immediate)
    }
  }

  private static func phase(of state: ActivityState) -> LiveActivityStatus.Phase {
    if state == .active || state == .stale { return .onShow }
    if state == .ended { return .ended }
    return state == .dismissed ? .gone : .unknown
  }
}

/// Answers the calls of lib/features/surfaces/data/live_activity_channel.dart.
@MainActor
enum LiveActivityChannel {
  static let name = "io.github.zadrya.app/live_activity"

  /// Not private: a test with the real system waits for its turn here.
  static let calls = CallsInOrder()

  static func register(with messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: name, binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      calls.add { result(await respond(to: call, with: LiveActivity(system: SystemLiveActivities()))) }
    }
  }

  /// A name, or `FlutterMethodNotImplemented`.
  static func respond(to call: FlutterMethodCall, with activity: LiveActivity) async -> Any {
    switch (call.method, call.arguments) {
    case ("look", _): return await activity.look()
    case ("start", let bytes as FlutterStandardTypedData): return await activity.start(bytes.data)
    case ("update", let bytes as FlutterStandardTypedData): return await activity.update(bytes.data)
    case ("end", _): return await activity.end()
    default: return FlutterMethodNotImplemented
    }
  }
}

/// Runs each piece of work when the one before it is over: a wipe ends the
/// Live Activity after a start that is under way, never before it.
@MainActor
final class CallsInOrder {
  private var last: Task<Void, Never>?

  func add(_ work: @escaping @MainActor () async -> Void) {
    let before = last
    last = Task {
      await before?.value
      await work()
    }
  }
}
