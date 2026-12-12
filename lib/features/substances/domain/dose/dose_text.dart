// SPDX-License-Identifier: GPL-3.0-or-later

/// The one rule for reading a dose the user types and for showing a stored
/// one, shared by the logging form (dose and deviation, ADR 0027) and the
/// custom unit form (dose per unit, ADR 0029).
library;

import 'package:meta/meta.dart';
import 'package:zadrya/features/substances/domain/dose/mass_unit.dart';

/// Why a typed dose is refused.
enum DoseTextError {
  /// Not ASCII digits with at most one separator, `.` or `,`, with digits
  /// on both sides.
  notANumber,

  /// A separator followed by exactly three digits after a whole part that
  /// is not zero, such as `1.500` or `1,500`: it could mean one and a half
  /// or fifteen hundred, in either language.
  ambiguous,

  /// More than [maxDoseSignificantDigits] significant digits: storing it
  /// would round it.
  tooPrecise,

  /// Outside [minTypedDose] to [maxTypedDose].
  outOfRange,

  /// Zero: not an ingestion, and not a dose per unit. An unknown dose is
  /// left empty or switched to unknown instead.
  zero,
}

/// What a dose field holds.
@immutable
sealed class DoseText {
  const new();
}

/// Nothing typed: no dose (unknown), never zero.
final class DoseTextEmpty extends DoseText {
  /// Creates the result.
  const new();

  @override
  bool operator ==(Object other) => other is DoseTextEmpty;

  @override
  int get hashCode => (DoseTextEmpty).hashCode;
}

/// Text that is not a dose.
final class DoseTextInvalid extends DoseText {
  /// Creates the result.
  const new(this.error);

  /// Why.
  final DoseTextError error;

  @override
  bool operator ==(Object other) =>
      other is DoseTextInvalid && other.error == error;

  @override
  int get hashCode => Object.hash(DoseTextInvalid, error);

  @override
  String toString() => 'DoseTextInvalid(${error.name})';
}

/// A dose from [minTypedDose] to [maxTypedDose].
final class DoseTextValue extends DoseText {
  /// Creates the result.
  const new(this.value);

  /// The number typed.
  final double value;

  @override
  bool operator ==(Object other) =>
      other is DoseTextValue && other.value == value;

  @override
  int get hashCode => Object.hash(DoseTextValue, value);

  @override
  String toString() => 'DoseTextValue($value)';
}

/// The smallest dose accepted, in any unit.
const minTypedDose = 0.000001;

/// The largest dose accepted, in any unit.
const maxTypedDose = 1000000.0;

/// The most significant digits a typed dose may have. Any decimal with at
/// most 15 significant digits reads back from the nearest double as the
/// same text, so a dose is never rounded when it is stored.
const maxDoseSignificantDigits = 15;

final _number = RegExp(r'^([0-9]+)(?:([.,])([0-9]+))?$');
final _leadingZeros = RegExp('^0+');
final _trailingZeros = RegExp(r'0+$');

/// Reads [text] as a dose. The rule does not depend on the app's language:
///
/// - empty (or white space) is no dose, never zero;
/// - otherwise ASCII digits with at most one separator, `.` or `,`, with
///   digits on both sides: a decimal keypad follows the device region, not
///   the app's language, so either is read as the decimal separator when
///   it is the only one;
/// - a separator followed by exactly three digits could group thousands in
///   either language (`1.000` is one thousand to a European habit, one to
///   an English one), so it is refused rather than guessed, unless the
///   whole part is zero (`0.125` groups nothing);
/// - zero is refused ([DoseTextError.zero]);
/// - more than [maxDoseSignificantDigits] significant digits are refused
///   because storing them would round them, and so is a value outside
///   [minTypedDose] to [maxTypedDose].
DoseText parseDoseText(String text) {
  final trimmed = text.trim();
  if (trimmed.isEmpty) return const DoseTextEmpty();
  final match = _number.firstMatch(trimmed);
  if (match == null) return const DoseTextInvalid(DoseTextError.notANumber);
  final whole = match.group(1)!;
  final fraction = match.group(3) ?? '';
  final significant = '$whole${fraction.replaceFirst(_trailingZeros, '')}'
      .replaceFirst(_leadingZeros, '');
  if (significant.isEmpty) return const DoseTextInvalid(DoseTextError.zero);
  if (fraction.length == 3 && whole.replaceFirst(_leadingZeros, '') != '') {
    return const DoseTextInvalid(DoseTextError.ambiguous);
  }
  if (significant.length > maxDoseSignificantDigits) {
    return const DoseTextInvalid(DoseTextError.tooPrecise);
  }
  final value = double.parse(fraction.isEmpty ? whole : '$whole.$fraction');
  if (value < minTypedDose || value > maxTypedDose) {
    return const DoseTextInvalid(DoseTextError.outOfRange);
  }
  return DoseTextValue(value);
}

/// [value] as a dose is shown: the shortest text that reads back as the
/// value rounded to 15 significant digits ([roundDose]), so `150.2`, never
/// `150.199999999999989`; in plain digits (never an exponent such as
/// `1e-7`, which reads as a dose of 1 at a glance, so a value from an
/// import outside the accepted range is never shown as 0 or as 1); without
/// a zero fraction; with [decimalSeparator] (`.` or `,`) and no grouping
/// separator, which could read as a decimal one.
String formatDoseText(double value, {required String decimalSeparator}) {
  if (decimalSeparator != '.' && decimalSeparator != ',') {
    throw ArgumentError.value(
      decimalSeparator,
      'decimalSeparator',
      'not a point or a comma',
    );
  }
  var text = _plainDigits(roundDose(value).toString());
  if (text.endsWith('.0')) text = text.substring(0, text.length - 2);
  return text.replaceAll('.', decimalSeparator);
}

/// [shortest], a double's `toString`, with its exponent (if any) written
/// out: `1.5e-7` is `0.00000015`, `1e+21` is `1000000000000000000000`.
String _plainDigits(String shortest) {
  final e = shortest.indexOf('e');
  if (e < 0) return shortest;
  final negative = shortest.startsWith('-');
  final mantissa = shortest.substring(negative ? 1 : 0, e);
  final exponent = int.parse(shortest.substring(e + 1));
  final point = mantissa.indexOf('.');
  final digits = mantissa.replaceFirst('.', '');
  // Where the decimal point falls, counted in digits from the left.
  final at = (point < 0 ? mantissa.length : point) + exponent;
  final String plain;
  if (at <= 0) {
    plain = '0.${'0' * -at}$digits';
  } else if (at >= digits.length) {
    plain = digits + '0' * (at - digits.length);
  } else {
    plain = '${digits.substring(0, at)}.${digits.substring(at)}';
  }
  return negative ? '-$plain' : plain;
}
