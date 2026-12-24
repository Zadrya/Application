// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import WidgetKit

/// Draws one entry of the widget.
struct ActiveExperienceView: View {
  let entry: ActiveExperienceEntry

  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.redactionReasons) private var redactionReasons

  var body: some View {
    let colors = WidgetColors(colorScheme)
    content(colors)
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
      .containerBackground(colors.background, for: .widget)
  }

  @ViewBuilder
  private func content(_ colors: WidgetColors) -> some View {
    // While the system hides private content, all of it goes and not only its
    // texts: it covers no shape by itself, and a curve can tell a substance.
    switch redactionReasons.contains(.privacy) ? .nothing : entry.content {
    case .nothing:
      NothingToShowView(colors: colors)
    case .active(let span):
      ActiveView(span: span, named: nil, date: entry.date, colors: colors)
    case .activeNamed(let span, let named):
      ActiveView(span: span, named: named, date: entry.date, colors: colors)
    }
  }
}

/// The same for every reason there is nothing to draw. It does not say that
/// nothing is active (docs/adr/0053-content-of-surfaces-outside-the-app.md,
/// Nothing to show).
private struct NothingToShowView: View {
  let colors: WidgetColors

  var body: some View {
    Text("widget.nothing")
      .font(.headline)
      .foregroundStyle(colors.text)
      .minimumScaleFactor(0.6)
      .frame(maxWidth: .infinity, maxHeight: .infinity)
  }
}

private struct ActiveView: View {
  let span: SurfaceSpan
  /// Nil while names are hidden.
  let named: NamedSurface?
  let date: Date
  let colors: WidgetColors

  @Environment(\.widgetFamily) private var family

  var body: some View {
    // With a large text the parts that do not fit are left out whole.
    ViewThatFits(in: .vertical) {
      if family == .systemMedium {
        HStack(alignment: .top, spacing: 16) {
          elapsed.frame(maxWidth: .infinity, alignment: .leading)
          if named != nil {
            VStack(alignment: .leading, spacing: 6) {
              curve
              notes
            }
            .frame(maxWidth: .infinity, alignment: .leading)
          }
        }
      } else {
        VStack(alignment: .leading, spacing: 8) {
          elapsed
          curve
        }
      }
      elapsed
      time
    }
    .foregroundStyle(colors.text)
    .privacySensitive()
    .accessibilityElement(children: .combine)
    // Also where the small size has no room for it.
    .accessibilityValue(end)
  }

  private var elapsed: some View {
    VStack(alignment: .leading, spacing: 2) {
      if let named {
        Text(verbatim: named.substance)
          .font(.headline)
          .lineLimit(2)
          .minimumScaleFactor(0.7)
      }
      // Two texts: a choice between two literals could be a plain string.
      (named == nil ? Text("widget.sinceEntry") : Text("widget.since"))
        .font(.caption)
        .foregroundStyle(colors.secondaryText)
      time
    }
  }

  /// The system counts, within the interval only: never on after the end.
  private var time: some View {
    Text(timerInterval: span.lastTakenAt...span.showUntil, countsDown: false)
      .font(.title2.weight(.semibold))
      .monospacedDigit()
      .lineLimit(1)
      .minimumScaleFactor(0.5)
  }

  @ViewBuilder
  private var curve: some View {
    if let curve = named?.curve {
      CurveView(curve: curve, end: span.showUntil, now: date, colors: colors)
        .frame(minHeight: 28, maxHeight: .infinity)
        .accessibilityElement()
        // Two texts: a choice between two literals would be a plain string.
        .accessibilityLabel(curve.isApproximate ? Text("widget.curveEstimate") : Text("widget.curve"))
    }
  }

  @ViewBuilder
  private var notes: some View {
    if let named {
      VStack(alignment: .leading, spacing: 2) {
        if named.curve?.isApproximate == true { Text("widget.estimate").accessibilityHidden(true) }
        // Read as the value of the whole, at every size.
        end.accessibilityHidden(true)
      }
      .font(.caption2)
      .foregroundStyle(colors.secondaryText)
    }
  }

  /// Empty while names are hidden: the end tells too much then.
  private var end: Text {
    guard let named else { return Text(verbatim: "") }
    return named.isEndKnown ? until : Text("widget.endUnknown")
  }

  /// Dates and not their text, so that a change of the time zone moves them.
  private var until: Text {
    let time = Text(span.showUntil, style: .time)
    guard span.endNeedsDate(at: date) else { return Text("widget.until \(time)") }
    return Text("widget.until \(Text(span.showUntil, style: .date)) \(time)")
  }
}

/// The mini curve, with a line where `now` is. It has no base line: one would
/// read as "no effects" where the curve has a gap.
private struct CurveView: View {
  let curve: SurfaceCurve
  let end: Date
  let now: Date
  let colors: WidgetColors

  /// Half the widest stroke, and the radius of a dot.
  private static let inset: CGFloat = 2

  var body: some View {
    GeometryReader { geometry in
      let rect = CGRect(origin: .zero, size: geometry.size)
      let line = CurveLine(curve, in: rect, inset: Self.inset)
      let marker = CurveLine.markerX(of: now, on: curve, until: end, in: rect, inset: Self.inset)
      if let markerX = marker {
        Path { path in
          path.move(to: CGPoint(x: markerX, y: rect.minY))
          path.addLine(to: CGPoint(x: markerX, y: rect.maxY))
        }
        .stroke(colors.now, lineWidth: 1)
      }
      ZStack {
        path(line.solid)
          .stroke(colors.curve, style: StrokeStyle(lineWidth: 2, lineJoin: .round))
        path(line.dashed)
          .stroke(colors.curve, style: StrokeStyle(lineWidth: 2, lineJoin: .round, dash: [2, 2]))
        Path { path in
          for dot in line.dots {
            path.addEllipse(
              in: CGRect(origin: dot, size: .zero).insetBy(dx: -Self.inset, dy: -Self.inset))
          }
        }
        .fill(colors.curve)
      }
      .compositingGroup()
      .opacity(curve.isApproximate ? 0.5 : 1)
      .widgetAccentable()
    }
  }

  private func path(_ lines: [[CGPoint]]) -> Path {
    Path { path in
      for line in lines { path.addLines(line) }
    }
  }
}
