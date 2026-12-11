// SPDX-License-Identifier: GPL-3.0-or-later

/// Argument checks shared by the journal value types. Each one is at least as
/// strict as a constraint of schema v1 (lib/core/database/tables.dart), so a
/// value that passes can be stored and reads back equal.
library;

/// The canonical lowercase UUIDv7 with the RFC variant, as `UuidV7` writes it.
final _uuidV7 = RegExp(
  r'^[0-9a-f]{8}-[0-9a-f]{4}-7[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
);

/// An IANA time zone identifier, such as "UTC", "Europe/Madrid" or
/// "America/Argentina/Buenos_Aires".
final _ianaZone = RegExp(r'^[A-Za-z0-9_+-]+(/[A-Za-z0-9_+-]+)*$');

/// Throws unless [value] is a canonical UUIDv7.
void checkUuidV7(String value, String name) {
  if (!_uuidV7.hasMatch(value)) {
    throw ArgumentError.value(value, name, 'not a canonical UUIDv7');
  }
}

/// Throws unless [value] is a UTC instant with no part below a millisecond,
/// the precision of the database.
void checkInstant(DateTime value, String name) {
  if (!value.isUtc) throw ArgumentError.value(value, name, 'not UTC');
  if (value.microsecond != 0) {
    throw ArgumentError.value(value, name, 'finer than a millisecond');
  }
}

/// Throws unless [value] has a character other than white space.
void checkNotBlank(String value, String name) {
  if (value.trim().isEmpty) throw ArgumentError.value(value, name, 'empty');
}

/// Throws unless [value] looks like an IANA time zone identifier.
void checkZoneId(String value, String name) {
  if (!_ianaZone.hasMatch(value)) {
    throw ArgumentError.value(value, name, 'not an IANA zone identifier');
  }
}

/// Throws unless [value] is finite and not negative.
void checkNonNegative(double value, String name) {
  if (!value.isFinite || value < 0) {
    throw ArgumentError.value(value, name, 'not a finite, non-negative number');
  }
}

/// Throws unless [value] is a 32-bit color, 0xAARRGGBB.
void checkColor(int value, String name) {
  if (value < 0 || value > 0xFFFFFFFF) {
    throw ArgumentError.value(value, name, 'not a 32-bit color');
  }
}
