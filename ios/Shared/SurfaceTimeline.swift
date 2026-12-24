// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// The widget that shows `SurfaceContent`. A widget of any other kind does not
/// read the file, and is no reason to write it
/// (docs/adr/0057-ios-widget-extension.md).
enum SurfaceWidget {
  static let kind = "ActiveExperience"
}

/// What a widget draws and when, decided ahead: the system draws the entries
/// without running the app or the extension.
struct SurfaceTimeline: Equatable {
  struct Entry: Equatable {
    /// From when it is drawn.
    let date: Date
    /// `nothing`, or a content that is visible at `date`.
    let content: SurfaceContent
  }

  /// In order, never empty. The first is at `now`.
  let entries: [Entry]
  /// When to read the file again without being asked; nil for never, since the
  /// app asks for a new timeline after every write and delete.
  let readAgainAt: Date?

  /// How many steps the marker of the curve takes from now to the end at most.
  static let maxSteps = 48
  /// The shortest step: the system asks for at least about five minutes.
  static let minStep: TimeInterval = 5 * 60
  /// How long to wait for a file that is there and cannot be read yet, as
  /// before the first unlock after a restart.
  static let unreadableWait: TimeInterval = 15 * 60

  init(file: SurfaceFile.Reading, now: Date) {
    switch file {
    case .unreadable:
      entries = [Entry(date: now, content: .nothing)]
      readAgainAt = now.addingTimeInterval(Self.unreadableWait)
    case .content(let content):
      entries = Self.dates(of: content, from: now).map {
        Entry(date: $0, content: content.visible(at: $0))
      }
      readAgainAt = nil
    }
  }

  /// `now`, then what is needed until the content ends, its end last. The
  /// elapsed time needs none of them, only the marker of a curve moves.
  private static func dates(of content: SurfaceContent, from now: Date) -> [Date] {
    let span: SurfaceSpan
    var hasCurve = false
    switch content {
    case .nothing: return [now]
    case .active(let active): span = active
    case .activeNamed(let active, let named): (span, hasCurve) = (active, named.curve != nil)
    }
    guard now < span.showUntil else { return [now] }
    // The clock was set back: nothing until the last dose.
    let start = max(now, span.lastTakenAt)
    var dates = start > now ? [now, start] : [now]
    if hasCurve {
      let step = max(span.showUntil.timeIntervalSince(start) / Double(maxSteps), minStep)
      var next = start.addingTimeInterval(step)
      // A last step shorter than half a one is left to the end.
      while span.showUntil.timeIntervalSince(next) > step / 2 {
        dates.append(next)
        next = next.addingTimeInterval(step)
      }
    }
    return dates + [span.showUntil]
  }
}

extension SurfaceSpan {
  /// Whether the time of day alone does not say when `showUntil` is.
  func endNeedsDate(at now: Date) -> Bool {
    showUntil.timeIntervalSince(now) >= 24 * 60 * 60
  }
}
