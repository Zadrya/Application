// SPDX-License-Identifier: GPL-3.0-or-later

/// Argument checks shared by the journal value types. Each one is at least as
/// strict as a constraint of schema v1 (lib/core/database/tables.dart), so a
/// value that passes can be stored and reads back equal.
library;

import 'package:zadrya/core/domain/time_zone_id.dart';
import 'package:zadrya/core/domain/uuid_v7_text.dart';

export 'package:zadrya/core/domain/uuid_v7_text.dart';

/// Throws unless [value] is a canonical UUIDv7.
void checkUuidV7(String value, String name) {
  if (!isUuidV7(value)) {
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
  if (!looksLikeIanaZone(value)) {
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
