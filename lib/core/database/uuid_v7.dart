// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math';

/// Generates UUIDv7 identifiers (RFC 9562, section 5.7), the text primary keys
/// of every table (docs/SPEC.md, "Local data model": Conventions).
///
/// The first 48 bits are the Unix time in milliseconds, so identifiers created
/// later sort later as text; the remaining 74 bits are random.
final class UuidV7 {
  /// Creates a generator. [clock] and [random] are for tests; the app uses
  /// the system clock and the platform's secure generator.
  new({DateTime Function()? clock, Random? random})
    : _clock = clock ?? DateTime.now,
      _random = random ?? Random.secure();

  /// Matches the canonical lowercase form of a UUIDv7 with the RFC variant.
  static final pattern = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-7[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
  );

  final DateTime Function() _clock;
  final Random _random;

  /// A new identifier in canonical lowercase form, 36 characters long.
  String next() {
    final millis = _clock().millisecondsSinceEpoch;
    if (millis < 0 || millis >= 1 << 48) {
      throw StateError('the clock is outside the UUIDv7 time range');
    }
    final bytes = List<int>.filled(16, 0);
    for (var i = 0; i < 6; i++) {
      bytes[i] = (millis >> (8 * (5 - i))) & 0xff;
    }
    for (var i = 6; i < 16; i++) {
      bytes[i] = _random.nextInt(256);
    }
    bytes[6] = 0x70 | (bytes[6] & 0x0f); // version 7
    bytes[8] = 0x80 | (bytes[8] & 0x3f); // variant 10

    final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return [
      hex.substring(0, 8),
      hex.substring(8, 12),
      hex.substring(12, 16),
      hex.substring(16, 20),
      hex.substring(20),
    ].join('-');
  }

  /// The creation time encoded in [id], a UUIDv7 in canonical form.
  ///
  /// Throws [FormatException] when [id] is not one.
  static DateTime timestampOf(String id) {
    if (!pattern.hasMatch(id)) {
      throw FormatException('not a canonical UUIDv7', id);
    }
    final millis = int.parse(
      id.substring(0, 8) + id.substring(9, 13),
      radix: 16,
    );
    return DateTime.fromMillisecondsSinceEpoch(millis, isUtc: true);
  }
}
