// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import WidgetKit

/// The active experience (docs/SPEC.md, UC-10): the time since the last
/// ingestion and, while names are visible, the substance and a mini curve. It
/// draws what the app wrote and decides nothing about it. A tap opens the app.
struct ActiveExperienceWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: SurfaceWidget.kind, provider: ActiveExperienceProvider()) { entry in
      ActiveExperienceView(entry: entry)
    }
    .configurationDisplayName("widget.name")
    .description("widget.description")
    // Not the families of the Lock Screen, which anyone can read, and where a
    // dashed line cannot be told from a solid one.
    .supportedFamilies([.systemSmall, .systemMedium])
    // Where others may see it, or on another device. The user can still choose
    // to put it there.
    .disfavoredLocations([.standBy, .iPhoneWidgetsOnMac], for: [.systemSmall, .systemMedium])
  }
}

struct ActiveExperienceEntry: TimelineEntry {
  let date: Date
  let content: SurfaceContent

  init(_ entry: SurfaceTimeline.Entry) {
    date = entry.date
    content = entry.content
  }
}

struct ActiveExperienceProvider: TimelineProvider {
  /// Nothing of the journal, and nothing that looks like it.
  func placeholder(in context: Context) -> ActiveExperienceEntry {
    ActiveExperienceEntry(.init(date: .now, content: .nothing))
  }

  /// Also what the list of widgets shows: never a made-up experience, which
  /// could be taken for a real one.
  func getSnapshot(in context: Context, completion: @escaping (ActiveExperienceEntry) -> Void) {
    completion(ActiveExperienceEntry(timeline().entries[0]))
  }

  func getTimeline(
    in context: Context, completion: @escaping (Timeline<ActiveExperienceEntry>) -> Void
  ) {
    let timeline = timeline()
    completion(
      Timeline(
        entries: timeline.entries.map(ActiveExperienceEntry.init),
        policy: timeline.readAgainAt.map { .after($0) } ?? .never))
  }

  private func timeline() -> SurfaceTimeline {
    SurfaceTimeline(file: SurfaceFile.read(), now: .now)
  }
}
