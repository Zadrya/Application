// SPDX-License-Identifier: GPL-3.0-or-later

import ActivityKit
import Foundation

/// The Live Activity of the active experience
/// (docs/adr/0057-ios-widget-extension.md, The Live Activity).
struct ActiveExperienceAttributes: ActivityAttributes {
  /// What the system keeps and draws. The fixed part above has nothing: it
  /// could never be changed, not even to take a hidden name off.
  struct ContentState: Codable, Hashable {
    /// The content as the app wrote it, the same bytes as the file of the
    /// widget. As `Data`, a description of this value is only its length.
    let bytes: Data

    /// Without a name or a time: what one that is ended leaves behind.
    static let nothing = Self(bytes: Data(#"{"version":1,"state":"none"}"#.utf8))

    /// What the bytes say; `nothing` for any this app would not write.
    var content: SurfaceContent { SurfaceContent(bytes: bytes) }

    /// The most bytes ActivityKit takes for the fixed part and the state,
    /// encoded. It says nothing about an update that has more.
    static let maxEncodedBytes = 4096

    /// Whether the system takes it.
    var fits: Bool {
      guard let encoded = try? JSONEncoder().encode(self) else { return false }
      // The fixed part is `{}`; a few bytes are left for how they are joined.
      return encoded.count <= Self.maxEncodedBytes - 64
    }

    /// What to draw. The system says that it is out of date from `showUntil`
    /// on; the app may not have run since, so nothing of it is shown then.
    func content(isStale: Bool, at now: Date) -> SurfaceContent {
      isStale ? .nothing : content.visible(at: now)
    }
  }
}

extension SurfaceContent {
  /// When the experience was last added to and when it ends, with names or
  /// without; nil when there is nothing to show.
  var span: SurfaceSpan? {
    switch self {
    case .nothing: return nil
    case .active(let span), .activeNamed(let span, _): return span
    }
  }
}
