// SPDX-License-Identifier: GPL-3.0-or-later

import ActivityKit
import SwiftUI
import WidgetKit

/// The Live Activity of the active experience: on the Lock Screen, as a banner
/// on a phone without a Dynamic Island, and in the island. It draws what the
/// app gave the system and decides nothing about it. It has no link, so a tap
/// opens the app.
struct ActiveExperienceLiveActivity: Widget {
  var body: some WidgetConfiguration {
    ActivityConfiguration(for: ActiveExperienceAttributes.self) { context in
      LockScreenView(content: context.shown)
    } dynamicIsland: { context in
      // Without a name in the small looks: they stay on the screen over other
      // apps, for anyone who looks at the phone.
      DynamicIsland {
        DynamicIslandExpandedRegion(.bottom) {
          LiveActivityView(content: context.shown, colors: .island)
        }
      } compactLeading: {
        IslandSymbol(content: context.shown)
      } compactTrailing: {
        IslandTime(content: context.shown)
      } minimal: {
        IslandSymbol(content: context.shown)
      }
    }
  }
}

extension ActivityViewContext where Attributes == ActiveExperienceAttributes {
  fileprivate var shown: SurfaceContent { state.content(isStale: isStale, at: .now) }
}

private struct LockScreenView: View {
  let content: SurfaceContent

  @Environment(\.colorScheme) private var colorScheme

  var body: some View {
    let colors = WidgetColors(colorScheme)
    LiveActivityView(content: content, colors: colors)
      .padding(16)
      .activityBackgroundTint(colors.background)
      .activitySystemActionForegroundColor(colors.text)
  }
}

/// The same as the medium widget, without the line of the present time: the
/// system does not draw a Live Activity again by itself, so it would stand
/// still.
private struct LiveActivityView: View {
  let content: SurfaceContent
  let colors: WidgetColors

  @Environment(\.redactionReasons) private var redactionReasons

  var body: some View {
    // While the system hides private content all of it goes, as in the widget.
    switch redactionReasons.contains(.privacy) ? .nothing : content {
    case .nothing:
      NothingToShowView(colors: colors)
        // It takes all the height it is offered otherwise.
        .fixedSize(horizontal: false, vertical: true)
    case .active(let span):
      ActiveView(span: span, named: nil, look: .liveActivity, colors: colors)
    case .activeNamed(let span, let named):
      ActiveView(span: span, named: named, look: .liveActivity, colors: colors)
    }
  }
}

private struct IslandSymbol: View {
  let content: SurfaceContent

  var body: some View {
    Image(systemName: "clock")
      .foregroundStyle(WidgetColors.island.text)
      .accessibilityLabel(label)
  }

  private var label: Text {
    switch content {
    case .nothing: return Text("widget.nothing")
    case .active: return Text("widget.sinceEntry")
    case .activeNamed: return Text("widget.since")
    }
  }
}

private struct IslandTime: View {
  let content: SurfaceContent

  var body: some View {
    if let span = content.span {
      ElapsedTime(span: span)
        .font(.caption)
        .multilineTextAlignment(.trailing)
        .foregroundStyle(WidgetColors.island.text)
        // Without a limit this text takes the whole width it is offered.
        .frame(maxWidth: 56)
        .privacySensitive()
    }
  }
}
