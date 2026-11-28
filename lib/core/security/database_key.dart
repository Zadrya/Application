// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show immutable;

/// The 256-bit key that encrypts the local database (docs/SPEC.md, "Local
/// data model": "Outside the database").
///
/// The bytes never appear in [toString], so a key cannot end up in a log or an
/// error message by accident.
@immutable
final class DatabaseKey {
  /// Wraps [bytes], which must be exactly [lengthInBytes] long.
  ///
  /// The bytes are copied, so later changes to [bytes] do not affect the key.
  new(List<int> bytes) : _bytes = Uint8List.fromList(bytes) {
    if (_bytes.length != lengthInBytes) {
      throw ArgumentError.value(
        '${_bytes.length} bytes',
        'bytes',
        'a database key is $lengthInBytes bytes long',
      );
    }
  }

  /// Generates a new key from [random], a cryptographically secure generator
  /// by default.
  ///
  /// Throws [UnsupportedError] when the platform has no secure random source.
  factory generate([Random? random]) {
    final source = random ?? Random.secure();
    return DatabaseKey(
      List<int>.generate(lengthInBytes, (_) => source.nextInt(256)),
    );
  }

  /// Parses the lowercase or uppercase hexadecimal form written by [toHex].
  ///
  /// Throws [FormatException] when [hex] is not exactly [lengthInBytes] bytes
  /// of hexadecimal digits.
  factory fromHex(String hex) {
    if (!_hexPattern.hasMatch(hex)) {
      // The value is not echoed: it may be a corrupted key.
      throw const FormatException(
        'a database key is $lengthInBytes bytes of hexadecimal digits',
      );
    }
    return DatabaseKey(
      List<int>.generate(
        lengthInBytes,
        (i) => int.parse(hex.substring(2 * i, 2 * i + 2), radix: 16),
      ),
    );
  }

  /// 256 bits.
  static const lengthInBytes = 32;

  static final _hexPattern = RegExp('^[0-9a-fA-F]{${2 * lengthInBytes}}\$');

  final Uint8List _bytes;

  /// A copy of the key bytes.
  Uint8List get bytes => Uint8List.fromList(_bytes);

  /// The key as lowercase hexadecimal, the form stored in the platform key
  /// store and passed to the database as a raw key.
  String toHex() {
    final buffer = StringBuffer();
    for (final byte in _bytes) {
      buffer.write(byte.toRadixString(16).padLeft(2, '0'));
    }
    return buffer.toString();
  }

  @override
  bool operator ==(Object other) {
    if (other is! DatabaseKey) return false;
    // Constant time over the full length, so a comparison does not leak how
    // many leading bytes match.
    var difference = 0;
    for (var i = 0; i < lengthInBytes; i++) {
      difference |= _bytes[i] ^ other._bytes[i];
    }
    return difference == 0;
  }

  /// A constant: a hash derived from the bytes would be a short, cheap
  /// function of the secret that could leak through hash maps, logs or
  /// timing. Keys are never used in large hashed collections, so the
  /// collisions cost nothing.
  @override
  int get hashCode => 0x5ADB;

  @override
  String toString() => 'DatabaseKey(<redacted>)';
}
