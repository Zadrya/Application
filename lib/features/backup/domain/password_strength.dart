// SPDX-License-Identifier: GPL-3.0-or-later

/// The export password rule and its strength meter (docs/SPEC.md,
/// Non-functional requirements: "minimum password of 10 characters with a
/// strength meter"; docs/adr/0039-export-kdf-and-cipher.md, "The password";
/// docs/adr/0047-export-password-strength.md).
///
/// Only [passwordMeetsMinimum] blocks an export. [estimatePasswordStrength]
/// is advice: a conservative estimate, computed on the device, that never
/// rates a password higher than its weakest plausible reading.
library;

import 'dart:math' as math;

import 'package:zadrya/features/backup/domain/common_passwords.dart';

/// The fewest runes an export password may have (ADR 0039).
const minimumPasswordRunes = 10;

/// Whether [password] is long enough to export with: at least
/// [minimumPasswordRunes] Unicode code points (Dart runes) as typed, with no
/// normalization, trimming or case folding (ADR 0039). An emoji is one rune;
/// "ñ" is one rune typed precomposed (NFC) and two typed as "n" and a
/// combining tilde (NFD).
bool passwordMeetsMinimum(String password) =>
    password.runes.length >= minimumPasswordRunes;

/// The meter's levels, weakest first (ADR 0047).
enum PasswordStrength {
  /// Below [minimumPasswordRunes]: the export is refused, whatever the
  /// variety.
  tooShort,

  /// Under [fairBits] bits of estimated guessing effort.
  weak,

  /// From [fairBits] to under [strongBits].
  fair,

  /// From [strongBits] to under [veryStrongBits].
  strong,

  /// [veryStrongBits] or more.
  veryStrong,
}

/// The lowest estimate, in bits, that is [PasswordStrength.fair].
const fairBits = 40.0;

/// The lowest estimate, in bits, that is [PasswordStrength.strong].
const strongBits = 60.0;

/// The lowest estimate, in bits, that is [PasswordStrength.veryStrong].
const veryStrongBits = 80.0;

/// Only the first [analyzedRunes] runes are credited: a longer password gets
/// no credit for the rest, which keeps the estimate fast enough for every
/// keystroke and can only understate it.
const analyzedRunes = 64;

/// The meter's level for [password] (ADR 0047): [PasswordStrength.tooShort]
/// below the minimum, otherwise the level of [estimatePasswordBits].
PasswordStrength estimatePasswordStrength(String password) {
  if (!passwordMeetsMinimum(password)) return PasswordStrength.tooShort;
  return strengthForBits(estimatePasswordBits(password));
}

/// The level of a long enough password whose estimate is [bits], compared at
/// 15 significant digits so that a sum of logarithms that lands on a
/// threshold is not pushed across it by rounding.
PasswordStrength strengthForBits(double bits) {
  final rounded = double.parse(bits.toStringAsPrecision(15));
  if (rounded >= veryStrongBits) return PasswordStrength.veryStrong;
  if (rounded >= strongBits) return PasswordStrength.strong;
  if (rounded >= fairBits) return PasswordStrength.fair;
  return PasswordStrength.weak;
}

/// A conservative estimate of the guesses needed for [password], as log2 of
/// the guesses (ADR 0047, "The estimate").
///
/// The password is cut into pieces, and each piece costs the cheapest of the
/// readings that fit it: a character guessed from the pool of the classes the
/// password uses, a run of one character, a sequence or keyboard walk, a year
/// or a date, a common word (case and leetspeak folded, also reversed), a
/// word-like run of letters, a separator, or a repeated unit. The estimate is
/// the cheapest way to cut the whole password, so it is never more than any
/// one reading.
double estimatePasswordBits(String password) {
  final runes = password.runes.take(analyzedRunes).toList();
  final chars = [for (final rune in runes) _Char(rune)];
  return _Estimator(_poolBits(chars)).bits(chars);
}

/// The classes a rune can count in. A combining mark, a variation selector, a
/// joiner or a skin tone modifier is a [mark]: it adds no pool and costs
/// [_markBits].
enum _Class { lower, upper, digit, symbol, other, mark }

/// The pool size each class adds when the password uses it. Letters outside
/// ASCII share the 26 of their case (no extra credit); characters with no
/// case outside ASCII (emoji, CJK, Arabic) count as 33, the ASCII symbols'.
const _poolSizes = <_Class, int>{
  _Class.lower: 26,
  _Class.upper: 26,
  _Class.digit: 10,
  _Class.symbol: 33,
  _Class.other: 33,
};

/// What a mark costs: it follows the character before it.
const _markBits = 1.0;

/// What a separator between words costs (a few common choices).
const _separatorBits = 2.0;

/// What a letter of a word-like run costs: about the information of English
/// text per letter, and less than a random diceware word per letter.
const _wordLetterBits = 2.0;

/// The shortest run of letters read as a word.
const _wordRunMinimum = 4;

/// What choosing a sequence or keyboard walk costs, before its length: about
/// 26 starting points, two directions and a few rows.
const _sequenceBits = 6.0;

/// A year from 1900 to 2099.
final double _yearBits = _log2(200);

/// A day of a century.
final double _dateBits = _log2(366 * 100);

const _separators = {' ', '-', '_', '.', ',', '/', '+', ':', ';'};

/// Keyboard rows and common walks, matched forwards and backwards.
const _keyboardWalks = [
  'qwertyuiop',
  'asdfghjkl',
  'asdfghjklñ',
  'zxcvbnm',
  'azertyuiop',
  'qsdfghjklm',
  'wxcvbn',
  'qwertzuiop',
  'yxcvbnm',
  '1234567890',
  r'!@#$%^&*()',
  'qazwsxedcrfvtgbyhnujmikolp',
  '1qaz2wsx3edc4rfv5tgb6yhn7ujm8ik9ol0p',
  'йцукенгшщзхъ',
  'фывапролджэ',
  'ячсмитьбю',
];

/// Leetspeak, read two ways where a character stands for two letters.
const _leetFirst = <String, String>{
  '4': 'a', '@': 'a', '3': 'e', '€': 'e', '1': 'i', '!': 'i', '|': 'i', //
  '0': 'o', r'$': 's', '5': 's', '7': 't', '+': 't', '8': 'b', '9': 'g',
  '6': 'g', '2': 'z', '(': 'c', '<': 'c',
};
final Map<String, String> _leetSecond = {
  ..._leetFirst,
  '1': 'l',
  '|': 'l',
  '9': 'q',
};

final _commonRanks = <String, int>{
  for (final (index, word) in commonPasswords.indexed) word: index + 1,
};

final int _longestCommonRunes = commonPasswords.fold<int>(
  0,
  (longest, word) => math.max(longest, word.runes.length),
);

double _log2(num value) => math.log(value) / math.ln2;

double _poolBits(List<_Char> chars) {
  final classes = {for (final char in chars) char.type};
  final pool = classes.fold<int>(
    0,
    (sum, type) => sum + (_poolSizes[type] ?? 0),
  );
  return pool == 0 ? 0 : _log2(pool);
}

/// One rune with what the rules read from it.
class _Char {
  new(this.rune)
    : text = String.fromCharCode(rune),
      lower = String.fromCharCode(rune).toLowerCase(),
      type = _classOf(rune);

  final int rune;
  final String text;

  /// [text] in lower case, which may be more than one rune ("İ").
  final String lower;
  final _Class type;

  bool get isLetter => type == _Class.lower || type == _Class.upper;
  bool get isUpper => type == _Class.upper;
}

_Class _classOf(int rune) {
  if (rune >= 0x30 && rune <= 0x39) return _Class.digit;
  if (rune >= 0x61 && rune <= 0x7a) return _Class.lower;
  if (rune >= 0x41 && rune <= 0x5a) return _Class.upper;
  if (rune < 0x80) return _Class.symbol;
  if (_isMark(rune)) return _Class.mark;
  final text = String.fromCharCode(rune);
  final lower = text.toLowerCase();
  if (lower == text.toUpperCase()) return _Class.other;
  return text == lower ? _Class.lower : _Class.upper;
}

bool _isMark(int rune) =>
    (rune >= 0x0300 && rune <= 0x036f) || // combining diacritical marks
    (rune >= 0x1ab0 && rune <= 0x1aff) ||
    (rune >= 0x1dc0 && rune <= 0x1dff) ||
    (rune >= 0x20d0 && rune <= 0x20ff) ||
    (rune >= 0xfe20 && rune <= 0xfe2f) ||
    (rune >= 0xfe00 && rune <= 0xfe0f) || // variation selectors
    (rune >= 0xe0100 && rune <= 0xe01ef) ||
    rune == 0x200c || // zero width non-joiner
    rune == 0x200d || // zero width joiner (emoji sequences)
    (rune >= 0x1f3fb && rune <= 0x1f3ff); // skin tone modifiers

/// The cheapest cut of a list of characters, with every repeated unit's own
/// estimate remembered.
class _Estimator {
  new(this.poolBits);

  final double poolBits;
  final _unitBits = <String, double>{};

  double bits(List<_Char> chars) {
    final best = List<double>.filled(chars.length + 1, 0);
    for (var end = 1; end <= chars.length; end++) {
      var cheapest = double.infinity;
      for (var start = 0; start < end; start++) {
        final cost = best[start] + _pieceBits(chars, start, end);
        if (cost < cheapest) cheapest = cost;
      }
      best[end] = cheapest;
    }
    return best[chars.length];
  }

  double _charBits(_Char char) =>
      char.type == _Class.mark ? _markBits : poolBits;

  double _pieceBits(List<_Char> chars, int start, int end) {
    final piece = chars.sublist(start, end);
    final length = piece.length;
    var cheapest = length == 1 ? _charBits(piece.single) : double.infinity;
    double consider(double cost) =>
        cheapest = cost < cheapest ? cost : cheapest;

    if (length == 1 && _separators.contains(piece.single.text)) {
      consider(_separatorBits);
    }
    if (length >= 3) {
      if (piece.every((char) => char.lower == piece.first.lower)) {
        consider(_charBits(piece.first) + _log2(length));
      }
      if (_isSequence(piece) || _isKeyboardWalk(piece)) {
        consider(_sequenceBits + _log2(length));
      }
      final wordBits = _wordBits(piece);
      if (wordBits != null) consider(wordBits);
    }
    if (length == 4 && _isYear(piece)) consider(_yearBits);
    if (length >= 6 && length <= 10 && _isDate(piece)) consider(_dateBits);
    if (length >= 4) {
      final repeat = _repeatBits(piece);
      if (repeat != null) consider(repeat);
    }
    return cheapest;
  }

  /// A unit of at least two runes repeated at least twice, as the unit's own
  /// estimate plus the number of repeats.
  double? _repeatBits(List<_Char> piece) {
    final length = piece.length;
    for (var unit = 2; unit <= length ~/ 2; unit++) {
      if (length % unit != 0) continue;
      var periodic = true;
      for (var i = unit; i < length && periodic; i++) {
        periodic = piece[i].rune == piece[i - unit].rune;
      }
      if (!periodic) continue;
      final unitChars = piece.sublist(0, unit);
      final key = String.fromCharCodes([for (final c in unitChars) c.rune]);
      final unitBits = _unitBits[key] ??= bits(unitChars);
      return unitBits + _log2(length ~/ unit);
    }
    return null;
  }
}

bool _isSequence(List<_Char> piece) {
  if (piece.any((char) => char.lower.runes.length != 1)) return false;
  final codes = [for (final char in piece) char.lower.runes.single];
  final step = codes[1] - codes[0];
  if (step != 1 && step != -1) return false;
  for (var i = 2; i < codes.length; i++) {
    if (codes[i] - codes[i - 1] != step) return false;
  }
  return true;
}

bool _isKeyboardWalk(List<_Char> piece) {
  final text = piece.map((char) => char.lower).join();
  final reversed = String.fromCharCodes(text.runes.toList().reversed);
  return _keyboardWalks.any(
    (walk) => walk.contains(text) || walk.contains(reversed),
  );
}

/// The cheapest word reading of a piece: a common word of the list (case,
/// leetspeak and reversal folded), or a word-like run of at least
/// [_wordRunMinimum] letters in one case pattern, where leetspeak may stand
/// for fewer letters than it leaves (it decorates a word, it does not replace
/// it).
double? _wordBits(List<_Char> piece) {
  double? cheapest;
  void consider(double cost) {
    if (cheapest == null || cost < cheapest!) cheapest = cost;
  }

  for (final leet in [_leetFirst, _leetSecond]) {
    final folded = [
      for (final char in piece)
        if (leet[char.text] case final letter?)
          _Char(letter.runes.single)
        else
          char,
    ];
    final substitutions = piece.where((c) => leet.containsKey(c.text)).length;
    if (!folded.every((char) => char.isLetter)) continue;
    final leetBits = substitutions > 0 ? 1.0 : 0.0;
    final caseBits = _caseBits(folded);
    final common = _commonBits(folded);
    if (common != null) {
      consider(common + (caseBits ?? _log2(piece.length) + 1) + leetBits);
    }
    if (caseBits != null &&
        piece.length >= _wordRunMinimum &&
        substitutions * 2 < piece.length) {
      consider(_wordLetterBits * piece.length + caseBits + leetBits);
    }
  }
  return cheapest;
}

/// The case pattern of a run of letters: 0 for lower case, 1 for upper case
/// or a capital first letter, null for any other mix.
double? _caseBits(List<_Char> letters) {
  if (letters.every((char) => !char.isUpper)) return 0;
  if (letters.every((char) => char.isUpper)) return 1;
  if (letters.first.isUpper && letters.skip(1).every((c) => !c.isUpper)) {
    return 1;
  }
  return null;
}

/// log2 of the rank of a common word, read forwards or (one bit more)
/// backwards.
double? _commonBits(List<_Char> letters) {
  if (letters.length > _longestCommonRunes) return null;
  final text = letters.map((char) => char.lower).join();
  final forwards = _commonRanks[text];
  if (forwards != null) return _log2(forwards + 1);
  final backwards =
      _commonRanks[String.fromCharCodes(text.runes.toList().reversed)];
  return backwards == null ? null : _log2(backwards + 1) + 1;
}

bool _isYear(List<_Char> piece) {
  final year = _digits(piece);
  return year != null && year >= 1900 && year <= 2099;
}

/// Six or eight digits, or three groups of digits with one separator, that
/// read as a date in a common order.
bool _isDate(List<_Char> piece) {
  final text = piece.map((char) => char.text).join();
  final grouped = RegExp(r'^(\d{1,4})([-/. ])(\d{1,2})\2(\d{1,4})$')
      .firstMatch(text);
  if (grouped != null) {
    final a = grouped.group(1)!;
    final b = int.parse(grouped.group(3)!);
    final c = grouped.group(4)!;
    if (a.length == 4 && c.length <= 2) {
      return _validDate(int.parse(a), b, int.parse(c));
    }
    if (a.length > 2 || (c.length != 2 && c.length != 4)) return false;
    final year = _fullYear(c);
    return _validDate(year, b, int.parse(a)) ||
        _validDate(year, int.parse(a), b);
  }
  if (!RegExp(r'^\d+$').hasMatch(text)) return false;
  int part(int from, int to) => int.parse(text.substring(from, to));
  if (text.length == 6) {
    final yearLast = _fullYear(text.substring(4));
    return _validDate(yearLast, part(2, 4), part(0, 2)) ||
        _validDate(yearLast, part(0, 2), part(2, 4)) ||
        _validDate(_fullYear(text.substring(0, 2)), part(2, 4), part(4, 6));
  }
  if (text.length == 8) {
    return _validDate(part(4, 8), part(2, 4), part(0, 2)) ||
        _validDate(part(4, 8), part(0, 2), part(2, 4)) ||
        _validDate(part(0, 4), part(4, 6), part(6, 8));
  }
  return false;
}

int _fullYear(String digits) {
  final value = int.parse(digits);
  return digits.length == 4 ? value : 1900 + value;
}

bool _validDate(int year, int month, int day) =>
    year >= 1900 &&
    year <= 2099 &&
    month >= 1 &&
    month <= 12 &&
    day >= 1 &&
    day <= 31;

int? _digits(List<_Char> piece) {
  if (piece.any((char) => char.type != _Class.digit)) return null;
  return int.parse(piece.map((char) => char.text).join());
}
