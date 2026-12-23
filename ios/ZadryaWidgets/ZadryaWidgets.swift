// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import WidgetKit

/// The widgets of the app (docs/adr/0057-ios-widget-extension.md).
@main
struct ZadryaWidgetBundle: WidgetBundle {
  var body: some Widget {
    PlaceholderWidget()
  }
}

/// The app's name, a brand that is the same in every language.
private let appName = "Zadrya"

/// Shows the app's name and nothing else: it reads no journal data. It stands
/// in until the widget of the active experience (docs/SPEC.md, UC-10).
struct PlaceholderWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "PlaceholderWidget", provider: PlaceholderProvider()) { _ in
      Text(verbatim: appName)
        .containerBackground(.background, for: .widget)
    }
    .configurationDisplayName(Text(verbatim: appName))
    .supportedFamilies([.systemSmall])
  }
}

struct PlaceholderEntry: TimelineEntry {
  let date: Date
}

/// One entry that never changes, so the system never has to ask again.
struct PlaceholderProvider: TimelineProvider {
  func placeholder(in context: Context) -> PlaceholderEntry {
    PlaceholderEntry(date: .now)
  }

  func getSnapshot(in context: Context, completion: @escaping (PlaceholderEntry) -> Void) {
    completion(PlaceholderEntry(date: .now))
  }

  func getTimeline(
    in context: Context, completion: @escaping (Timeline<PlaceholderEntry>) -> Void
  ) {
    completion(Timeline(entries: [PlaceholderEntry(date: .now)], policy: .never))
  }
}
