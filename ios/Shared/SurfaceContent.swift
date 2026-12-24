// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// When an experience was last added to, and when to stop showing it.
struct SurfaceSpan: Equatable {
  /// The elapsed time counts from here.
  let lastTakenAt: Date
  /// From here on nothing is shown.
  let showUntil: Date
}

/// The mini curve: how far the effects are along, never how strong.
struct SurfaceCurve: Equatable {
  static let pointCount = 33

  /// A stretch between two neighboring points that both have a height.
  struct Segment: Equatable {
    /// The index of its first point.
    let start: Int
    /// The effects of another dose may last here: the height is not the whole.
    let isDashed: Bool
  }

  /// The instant of the first point; the last is at `SurfaceSpan.showUntil`,
  /// the others evenly between.
  let startAt: Date
  /// Heights in percent of the highest, nil where none is known.
  let points: [Int?]
  /// The indices of the points that are not the whole.
  let partial: [Int]
  /// Whether to draw the whole curve as an estimate.
  let isApproximate: Bool

  /// The line, and nothing else: a gap is never drawn over, nor at zero.
  var segments: [Segment] {
    points.indices.filter { hasHeight($0) && hasHeight($0 + 1) }.map {
      Segment(start: $0, isDashed: partial.contains($0) || partial.contains($0 + 1))
    }
  }

  /// The points with a height that no segment touches, by index.
  var dots: [Int] {
    points.indices.filter { hasHeight($0) && !hasHeight($0 - 1) && !hasHeight($0 + 1) }
  }

  private func hasHeight(_ index: Int) -> Bool {
    points.indices.contains(index) && points[index] != nil
  }
}

/// What may be shown while names are visible.
struct NamedSurface: Equatable {
  let substance: String
  /// When false, `SurfaceSpan.showUntil` must not be shown as an end.
  let isEndKnown: Bool
  let curve: SurfaceCurve?
}

/// What a widget shows, as the app wrote it
/// (docs/adr/0053-content-of-surfaces-outside-the-app.md). It mirrors
/// lib/features/surfaces/domain/surface_content.dart and its codec: change
/// both together, with test/fixtures/surfaces/surface_content_file.json.
enum SurfaceContent: Equatable {
  /// Nothing to show. It never means that nothing is active.
  case nothing
  /// Something is active; names are hidden.
  case active(SurfaceSpan)
  case activeNamed(SurfaceSpan, NamedSurface)

  /// The content to draw at `now`: nothing once it is over, or before the last
  /// dose, when the clock was set back.
  func visible(at now: Date) -> SurfaceContent {
    switch self {
    case .active(let span), .activeNamed(let span, _):
      return span.lastTakenAt <= now && now < span.showUntil ? self : .nothing
    case .nothing:
      return .nothing
    }
  }
}

/// Reading the file, version 1.
extension SurfaceContent {
  /// The largest file a reader accepts.
  static let maxBytes = 4096

  /// The content of a file's `bytes`. Another version, or anything the app
  /// would not write, is nothing to show, never a part of the content.
  init(bytes: Data) {
    self = (try? Self.read(bytes)) ?? .nothing
  }

  private static func read(_ bytes: Data) throws -> SurfaceContent {
    guard bytes.count <= maxBytes,
      case .object(let fields) = try StrictJSONReader.value(of: bytes),
      fields["version"] == .integer(1), case .text(let state)? = fields["state"]
    else { throw SurfaceFormatError() }
    switch (state, fields.count) {
    case ("none", 2):
      return .nothing
    case ("active", 4):
      return .active(try span(fields))
    case ("activeNamed", fields["curve"] == nil ? 6 : 7):
      let span = try span(fields)
      return .activeNamed(span, try named(fields, span: span))
    default:
      throw SurfaceFormatError()
    }
  }

  private static func span(_ fields: [String: JSONValue]) throws -> SurfaceSpan {
    let span = SurfaceSpan(
      lastTakenAt: try instant(fields["lastTakenAt"]), showUntil: try instant(fields["showUntil"]))
    guard span.lastTakenAt < span.showUntil else { throw SurfaceFormatError() }
    return span
  }

  private static func named(
    _ fields: [String: JSONValue], span: SurfaceSpan
  ) throws -> NamedSurface {
    guard case .text(let substance)? = fields["substance"],
      case .flag(let isEndKnown)? = fields["isEndKnown"],
      substance.unicodeScalars.count <= 60,
      // The white space of Dart's `trim`, which counts a byte order mark.
      !substance.unicodeScalars.allSatisfy({ $0.properties.isWhitespace || $0 == "\u{FEFF}" })
    else { throw SurfaceFormatError() }
    let curve = try fields["curve"].map(Self.curve)
    if let curve, !isEndKnown || curve.startAt > span.lastTakenAt { throw SurfaceFormatError() }
    return NamedSurface(substance: substance, isEndKnown: isEndKnown, curve: curve)
  }

  private static func curve(_ value: JSONValue) throws -> SurfaceCurve {
    guard case .object(let fields) = value, fields.count == 4,
      case .flag(let isApproximate)? = fields["isApproximate"],
      case .array(let heights)? = fields["points"], heights.count == SurfaceCurve.pointCount,
      case .array(let indices)? = fields["partial"]
    else { throw SurfaceFormatError() }
    let points = try heights.map { $0 == .null ? nil : try integer($0, in: 0...100) }
    let partial = try indices.map { try integer($0, in: 0...(points.count - 1)) }
    guard points.contains(100), zip(partial, partial.dropFirst()).allSatisfy({ $0 < $1 }),
      partial.allSatisfy({ (points[$0] ?? 0) > 0 })
    else { throw SurfaceFormatError() }
    return SurfaceCurve(
      startAt: try instant(fields["startAt"]), points: points, partial: partial,
      isApproximate: isApproximate)
  }

  private static func integer(_ value: JSONValue?, in range: ClosedRange<Int>) throws -> Int {
    guard case .integer(let number)? = value, range.contains(number) else {
      throw SurfaceFormatError()
    }
    return number
  }

  /// Milliseconds since the Unix epoch, in the range of a Dart `DateTime`.
  private static func instant(_ value: JSONValue?) throws -> Date {
    let limit = 8_640_000_000_000_000
    return Date(timeIntervalSince1970: Double(try integer(value, in: -limit...limit)) / 1000)
  }
}

/// Where the app writes the content and its extension reads it: a directory of
/// its own in the container of the app group, excluded from backups
/// (docs/adr/0057-ios-widget-extension.md).
enum SurfaceFile {
  static let group = "group.io.github.zadrya.app"

  /// Nil when this build does not have the app group.
  static func container() -> URL? {
    FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)
  }

  /// Holds the file and nothing else, so deleting it leaves nothing behind.
  static func directory(in container: URL) -> URL {
    container.appendingPathComponent("surfaces", isDirectory: true)
  }

  static func url(in container: URL) -> URL {
    directory(in: container).appendingPathComponent("content.json", isDirectory: false)
  }

  /// What came of reading the file.
  enum Reading: Equatable {
    /// There is no file, or there is one and it was read; `nothing` also for
    /// one that this app would not write.
    case content(SurfaceContent)
    /// There is a file, and the system does not give it: before the first
    /// unlock after a restart.
    case unreadable
  }

  /// What the app last wrote.
  static func read(in container: URL? = SurfaceFile.container()) -> Reading {
    guard let container else { return .content(.nothing) }
    let path = url(in: container).path
    if let bytes = FileManager.default.contents(atPath: path) {
      return .content(SurfaceContent(bytes: bytes))
    }
    return FileManager.default.fileExists(atPath: path) ? .unreadable : .content(.nothing)
  }
}
