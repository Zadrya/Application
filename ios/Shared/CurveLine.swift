// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// The strokes of a mini curve in a rectangle
/// (docs/adr/0053-content-of-surfaces-outside-the-app.md, How a surface draws
/// the points). Nothing here draws over a gap.
struct CurveLine: Equatable {
  /// Each a line through at least two points.
  let solid: [[CGPoint]]
  /// The same, to be drawn dashed. Neighboring segments are one line, or the
  /// dashes would begin again at every point and look solid.
  let dashed: [[CGPoint]]
  /// Points that no line touches.
  let dots: [CGPoint]

  /// `inset` is kept free on every side, for the width of the strokes.
  init(_ curve: SurfaceCurve, in rect: CGRect, inset: CGFloat = 0) {
    let area = rect.insetBy(dx: inset, dy: inset)
    func point(_ index: Int) -> CGPoint? {
      curve.points[index].map { height in
        CGPoint(
          x: area.minX + area.width * CGFloat(index) / CGFloat(curve.points.count - 1),
          y: area.maxY - area.height * CGFloat(height) / 100)
      }
    }
    func lines(dashed: Bool) -> [[CGPoint]] {
      var runs: [ClosedRange<Int>] = []
      for start in curve.segments.filter({ $0.isDashed == dashed }).map(\.start) {
        if let last = runs.last, last.upperBound == start {
          runs[runs.count - 1] = last.lowerBound...(start + 1)
        } else {
          runs.append(start...(start + 1))
        }
      }
      return runs.map { $0.compactMap(point) }
    }
    solid = lines(dashed: false)
    dashed = lines(dashed: true)
    dots = curve.dots.compactMap(point)
  }

  /// Where `now` is across `rect`, with the same `inset`; nil outside the
  /// curve.
  static func markerX(
    of now: Date, on curve: SurfaceCurve, until end: Date, in rect: CGRect, inset: CGFloat = 0
  ) -> CGFloat? {
    let length = end.timeIntervalSince(curve.startAt)
    let elapsed = now.timeIntervalSince(curve.startAt)
    guard length > 0, (0...length).contains(elapsed) else { return nil }
    let area = rect.insetBy(dx: inset, dy: inset)
    return area.minX + area.width * CGFloat(elapsed / length)
  }
}
