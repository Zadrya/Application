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
  /// The whole line of an estimate, to be drawn dotted. It has no solid and no
  /// dashed part: `CurveNote` says in words that it is incomplete.
  let dotted: [[CGPoint]]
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
    func lines(_ segments: [SurfaceCurve.Segment]) -> [[CGPoint]] {
      var runs: [ClosedRange<Int>] = []
      for start in segments.map(\.start) {
        if let last = runs.last, last.upperBound == start {
          runs[runs.count - 1] = last.lowerBound...(start + 1)
        } else {
          runs.append(start...(start + 1))
        }
      }
      return runs.map { $0.compactMap(point) }
    }
    let drawn = curve.isApproximate ? [] : curve.segments
    solid = lines(drawn.filter { !$0.isDashed })
    dashed = lines(drawn.filter(\.isDashed))
    dotted = lines(curve.isApproximate ? curve.segments : [])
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

/// How the lines are stroked: always in the full color, since a weaker one
/// could not be told from the background.
enum CurveStroke {
  static let width: CGFloat = 2
  /// The length of a dash, then of a break.
  static let dash: [CGFloat] = [5, 3]
  /// Begins with the break, so that the shortest stretch is not one dash that
  /// looks solid.
  static let dashPhase: CGFloat = 5
  /// The diameter of a dot of a dotted line.
  static let dotWidth: CGFloat = 2.5
  /// Dashes of no length with round caps are dots; the second is from the
  /// middle of one to the next.
  static let dot: [CGFloat] = [0, 5]
  /// The diameter of a point that no line touches.
  static let pointWidth: CGFloat = 4
  /// Kept free around the curve.
  static let inset = pointWidth / 2
}

/// What has to be written next to a curve, at every size: a curve that needs a
/// note is not shown without it.
enum CurveNote {
  case estimate
  /// The heights are not the whole somewhere, which the dots do not show.
  case incompleteEstimate

  init?(_ curve: SurfaceCurve) {
    guard curve.isApproximate else { return nil }
    self = curve.partial.isEmpty ? .estimate : .incompleteEstimate
  }
}
