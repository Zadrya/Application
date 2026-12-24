// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// A value of the only JSON the surface content uses.
enum JSONValue: Equatable {
  case object([String: JSONValue])
  case array([JSONValue])
  case text(String)
  case integer(Int)
  case flag(Bool)
  case null
}

/// The file is not what this app writes. It says nothing of what is in it.
struct SurfaceFormatError: Error {}

/// Reads JSON as strictly as `parseStrictJson` in Dart, as far as the surface
/// content needs it (docs/adr/0053-content-of-surfaces-outside-the-app.md).
/// `JSONSerialization` lets a key given twice, `1.0` for `1` and more pass.
///
/// It also refuses what no field of the format can hold: a number with a
/// fraction or an exponent, a key outside ASCII (Swift finds a Kelvin sign
/// equal to a K), and more than three levels, so that no file can exhaust the
/// small stack of an extension.
struct StrictJSONReader {
  private let bytes: [UInt8]
  private var position = 0

  private static let maxDepth = 3
  private static let escapes: [UInt8: Unicode.Scalar] = [
    UInt8(ascii: "\""): "\"", UInt8(ascii: "\\"): "\\", UInt8(ascii: "/"): "/",
    UInt8(ascii: "b"): "\u{8}", UInt8(ascii: "f"): "\u{C}", UInt8(ascii: "n"): "\n",
    UInt8(ascii: "r"): "\r", UInt8(ascii: "t"): "\t"
  ]

  private init(_ data: Data) {
    bytes = Array(data)
  }

  /// The one value in `data`, which must be UTF-8 text.
  static func value(of data: Data) throws -> JSONValue {
    guard String(data: data, encoding: .utf8) != nil else { throw SurfaceFormatError() }
    var reader = StrictJSONReader(data)
    let value = try reader.value(depth: 0)
    guard reader.next() == nil else { throw SurfaceFormatError() }
    return value
  }

  /// `bytes` as text. They are UTF-8, since the whole file is and they are cut
  /// only at ASCII characters; unlike `String(bytes:encoding:)`, nothing is
  /// said to drop a byte order mark.
  private static func string(_ bytes: some Collection<UInt8>) -> String {
    // swiftlint:disable:next optional_data_string_conversion
    String(decoding: bytes, as: UTF8.self)
  }

  /// The next byte that is not white space, without taking it.
  private mutating func next() -> UInt8? {
    while position < bytes.count, [0x20, 0x09, 0x0A, 0x0D].contains(bytes[position]) {
      position += 1
    }
    return position < bytes.count ? bytes[position] : nil
  }

  /// Takes `character` if it comes next, after any white space.
  private mutating func take(_ character: Unicode.Scalar) -> Bool {
    guard next() == UInt8(ascii: character) else { return false }
    position += 1
    return true
  }

  private mutating func value(depth: Int) throws -> JSONValue {
    guard depth <= Self.maxDepth else { throw SurfaceFormatError() }
    if take("{") { return .object(try members(depth: depth + 1)) }
    if take("[") { return .array(try elements(depth: depth + 1)) }
    if take("\"") { return .text(try string()) }
    for (word, value) in [("true", JSONValue.flag(true)), ("false", .flag(false)), ("null", .null)]
    where bytes[position...].starts(with: word.utf8) {
      position += word.utf8.count
      return value
    }
    return .integer(try integer())
  }

  private mutating func members(depth: Int) throws -> [String: JSONValue] {
    var members: [String: JSONValue] = [:]
    if take("}") { return members }
    repeat {
      guard take("\"") else { throw SurfaceFormatError() }
      let key = try string()
      guard key.utf8.allSatisfy({ $0 < 0x80 }), members[key] == nil, take(":") else {
        throw SurfaceFormatError()
      }
      members[key] = try value(depth: depth)
    } while take(",")
    guard take("}") else { throw SurfaceFormatError() }
    return members
  }

  private mutating func elements(depth: Int) throws -> [JSONValue] {
    var elements: [JSONValue] = []
    if take("]") { return elements }
    repeat {
      elements.append(try value(depth: depth))
    } while take(",")
    guard take("]") else { throw SurfaceFormatError() }
    return elements
  }

  /// The rest of a string, after its opening quote.
  private mutating func string() throws -> String {
    var text: [UInt8] = []
    while position < bytes.count {
      let byte = bytes[position]
      position += 1
      if byte == UInt8(ascii: "\"") { return Self.string(text) }
      if byte < 0x20 { throw SurfaceFormatError() }
      if byte == UInt8(ascii: "\\") {
        text += Array(String(Character(try escaped())).utf8)
      } else {
        text.append(byte)
      }
    }
    throw SurfaceFormatError()
  }

  /// The character of an escape, after its backslash.
  private mutating func escaped() throws -> Unicode.Scalar {
    guard position < bytes.count else { throw SurfaceFormatError() }
    let byte = bytes[position]
    position += 1
    if let scalar = Self.escapes[byte] { return scalar }
    guard byte == UInt8(ascii: "u") else { throw SurfaceFormatError() }
    var code = try hexadecimal()
    if (0xD800...0xDBFF).contains(code) {
      // The first half of a surrogate pair: the second must follow.
      guard bytes[position...].starts(with: "\\u".utf8) else { throw SurfaceFormatError() }
      position += 2
      let low = try hexadecimal()
      guard (0xDC00...0xDFFF).contains(low) else { throw SurfaceFormatError() }
      code = 0x10000 + ((code - 0xD800) << 10) + (low - 0xDC00)
    }
    // Nil for a second half alone.
    guard let scalar = Unicode.Scalar(code) else { throw SurfaceFormatError() }
    return scalar
  }

  private mutating func hexadecimal() throws -> UInt32 {
    let digits = bytes[position...].prefix(4)
    // The radix initializer alone would take a sign.
    guard digits.count == 4, digits.allSatisfy({ isxdigit(Int32($0)) != 0 }),
      let code = UInt32(Self.string(digits), radix: 16)
    else { throw SurfaceFormatError() }
    position += 4
    return code
  }

  /// An integer; what follows a fraction or an exponent is left, and refused.
  private mutating func integer() throws -> Int {
    let sign = take("-") ? "-" : ""
    let digits = bytes[position...].prefix { (0x30...0x39).contains($0) }
    position += digits.count
    guard digits.count == 1 || digits.first != 0x30,
      let value = Int(sign + Self.string(digits))
    else { throw SurfaceFormatError() }
    return value
  }
}
