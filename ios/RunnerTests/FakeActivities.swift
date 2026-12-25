// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

@testable import Runner

typealias LiveState = ActiveExperienceAttributes.ContentState

let activityStart: TimeInterval = 1_796_500_800
let activityEnd = Date(timeIntervalSince1970: activityStart + 6 * 3600)

/// The content of a file with one dose, `taken` then.
func activityBytes(_ substance: String? = "Caffeine", taken: TimeInterval = activityStart) -> Data {
  let taken = Int(taken) * 1000
  let times = #""lastTakenAt":\#(taken),"showUntil":\#(taken + 6 * 3_600_000)"#
  guard let substance else { return Data(#"{"version":1,"state":"active",\#(times)}"#.utf8) }
  return Data(
    #"{"version":1,"state":"activeNamed",\#(times),"substance":"\#(substance)","isEndKnown":true}"#
      .utf8)
}

/// ActivityKit in memory, with the Live Activities `old0`, `old1` and so on of
/// an earlier process.
@MainActor
final class FakeActivities: LiveActivities {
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
  /// How many pauses it takes until any is listed.
  var pausesUntilListed = 0

  private(set) var calls: [String] = []
  private(set) var staleDates: [Date] = []
  var pauses = 0

  private var shown: [LiveActivityStatus] = []
  private var ending: Set<String> = []

  init(_ phases: [LiveActivityStatus.Phase] = [], holding bytes: Data = Data()) {
    shown = phases.enumerated().map {
      LiveActivityStatus(id: "old\($0.offset)", phase: $0.element, state: LiveState(bytes: bytes))
    }
  }

  var all: [LiveActivityStatus] {
    if pauses < pausesUntilListed { return [] }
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

  func request(_ state: LiveState, staleDate: Date) throws -> String {
    calls.append("request")
    if let refusal { throw refusal }
    staleDates.append(staleDate)
    let id = "new\(calls.filter { $0 == "request" }.count)"
    shown.append(LiveActivityStatus(id: id, phase: newPhase, state: state))
    return id
  }

  func update(_ id: String, to state: LiveState, staleDate: Date) async {
    calls.append("update \(id)")
    guard !ignoresUpdates else { return }
    staleDates.append(staleDate)
    change(id, phase: phaseAfterUpdate, state: state)
  }

  func end(_ id: String, with state: LiveState) async {
    calls.append("end \(id)")
    if let phase = shown.first(where: { $0.id == id })?.phase {
      change(id, phase: phase, state: state)
    }
    if !staying.contains(id) { ending.insert(id) }
  }

  private func change(_ id: String, phase: LiveActivityStatus.Phase, state: LiveState? = nil) {
    shown = shown.map {
      $0.id == id ? LiveActivityStatus(id: id, phase: phase, state: state ?? $0.state) : $0
    }
  }
}
