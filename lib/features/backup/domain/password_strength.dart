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
/// password uses, a character and its case or shift partner, a run of one
/// character, a sequence, keyboard walk or numpad line, a year or a date, a
/// common word (case and leetspeak folded, also reversed), a word-like run of
/// letters, a separator, characters spaced by one repeated separator, or a
/// repeated unit. The estimate is the cheapest way to cut the whole password,
/// or to deal it into alternate blocks estimated apart, so it is never more
/// than any one reading.
///
/// A lone surrogate counts as U+FFFD, the character UTF-8 encodes it as: the
/// key is derived from those bytes (ADR 0039), so different lone surrogates
/// are one character to an attacker.
double estimatePasswordBits(String password) {
  final chars = [
    for (final rune in password.runes.take(analyzedRunes))
      _Char(rune >= 0xd800 && rune <= 0xdfff ? 0xfffd : rune),
  ];
  return _Estimator(_poolBits(chars)).bits(chars, 0, wordRuns: true);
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

/// What a character's case or shift partner costs after it, and what spacing
/// characters with one separator or dealing a password into alternate blocks
/// adds to the estimates of its parts.
const _patternBits = 1.0;

/// What a letter of a word-like run costs: about the information of English
/// text per letter, and less than a random diceware word per letter.
const _wordLetterBits = 2.0;

/// The shortest run of letters read as a word.
const _wordRunMinimum = 4;

/// What choosing a sequence, keyboard walk or numpad line costs, before its
/// length: about 26 starting points, two directions and a few rows.
const _sequenceBits = 6.0;

/// How many times a password is dealt into alternate blocks, and the block
/// sizes tried at the first deal (the second deals single characters): enough
/// for "Aa1!Bb2@" (dealt twice), cheap enough for every keystroke.
const _dealDepth = 2;
const _dealBlocks = [1, 2, 3];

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
  r'!qaz@wsx#edc$rfv%tgb^yhn&ujm*ik(ol)p',
  '1q2w3e4r5t6y7u8i9o0p',
  'йцукенгшщзхъ',
  'фывапролджэ',
  'ячсмитьбю',
];

final int _longestWalkRunes = _keyboardWalks.fold<int>(
  0,
  (longest, walk) => math.max(longest, walk.runes.length),
);

/// The numpad, as row and column: 7 8 9 / 4 5 6 / 1 2 3 / 0. A phone keypad
/// is the same grid upside down, so it has the same straight lines.
const _numpadKeys = <String, (int, int)>{
  '7': (0, 0), '8': (0, 1), '9': (0, 2), '4': (1, 0), '5': (1, 1), //
  '6': (1, 2), '1': (2, 0), '2': (2, 1), '3': (2, 2), '0': (3, 0),
};

/// The US shifted key of each digit and symbol key.
const _shifted = <String, String>{
  '1': '!', '2': '@', '3': '#', '4': r'$', '5': '%', '6': '^', '7': '&', //
  '8': '*', '9': '(', '0': ')', '-': '_', '=': '+', '[': '{', ']': '}',
  r'\': '|', ';': ':', "'": '"', ',': '<', '.': '>', '/': '?', '`': '~',
};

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
final List<Map<String, String>> _leetReadings = [_leetFirst, _leetSecond];

final _groupedDate = RegExp(r'^(\d{1,4})([-/. ])(\d{1,2})\2(\d{1,4})$');
final _onlyDigits = RegExp(r'^\d+$');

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
  bool get isSeparator => _separators.contains(text);

  /// The one rune of [lower], or null when lower case has more than one.
  int? get lowerRune {
    final runes = lower.runes;
    return runes.length == 1 ? runes.single : null;
  }

  /// Whether [other] is this character in the other case, or the other
  /// character of its key on a US keyboard.
  bool isPartnerOf(_Char other) =>
      (rune != other.rune && lower == other.lower && isLetter) ||
      _shifted[text] == other.text ||
      _shifted[other.text] == text;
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

/// The estimates of one password and of the parts it is read as, each part
/// estimated once.
class _Estimator {
  new(this.poolBits);

  final double poolBits;
  final _known = <String, double>{};

  /// The cheaper of the cheapest cut of [chars] and, at most [_dealDepth]
  /// deals deep, of dealing it into alternate blocks. Dealing breaks natural
  /// words apart, so the parts of a deal are not read as word-like runs
  /// ([wordRuns]), which would rate their letters 2 bits each.
  double bits(List<_Char> chars, int depth, {required bool wordRuns}) {
    if (chars.isEmpty) return 0;
    final text = String.fromCharCodes([for (final c in chars) c.rune]);
    final key = '$depth $wordRuns $text';
    final known = _known[key];
    if (known != null) return known;
    var cheapest = _cheapestCut(chars, depth, wordRuns: wordRuns);
    if (depth < _dealDepth) {
      for (final block in depth == 0 ? _dealBlocks : const [1]) {
        if (chars.length < 4 * block) break;
        final (even, odd) = _deal(chars, block);
        final cost =
            bits(even, depth + 1, wordRuns: false) +
            bits(odd, depth + 1, wordRuns: false) +
            _patternBits;
        if (cost < cheapest) cheapest = cost;
      }
    }
    return _known[key] = cheapest;
  }

  double _charBits(_Char char) =>
      char.type == _Class.mark ? _markBits : poolBits;

  /// The dynamic program over the cuts: every piece from each start is read
  /// as it grows, so no piece is copied.
  double _cheapestCut(List<_Char> chars, int depth, {required bool wordRuns}) {
    final n = chars.length;
    final common = _commonLengths(chars);
    final best = List<double>.filled(n + 1, double.infinity)..[0] = 0;
    // The estimate of the unit at each start and length, read once.
    final units = <int, double>{};
    for (var start = 0; start < n; start++) {
      final scan = _Scan(chars, start);
      for (var end = start + 1; end <= n; end++) {
        scan.add(chars[end - 1]);
        var cost = scan.cost(this, wordRuns: wordRuns);
        final length = end - start;
        // A unit of at least two runes repeated: the unit's estimate plus
        // the number of repeats.
        for (var unit = 2; unit <= length ~/ 2; unit++) {
          if (length % unit != 0) continue;
          if (common[start * (n + 1) + start + unit] < length - unit) continue;
          final unitBits = units[start * (n + 1) + unit] ??= bits(
            chars.sublist(start, start + unit),
            depth,
            wordRuns: wordRuns,
          );
          final repeat = unitBits + _log2(length ~/ unit);
          if (repeat < cost) cost = repeat;
          break;
        }
        // Characters spaced by one repeated separator ("p.a.s.s"): their own
        // estimate, the separator and the pattern.
        if (scan.spacedLength == length && length >= 5 && length.isOdd) {
          final spaced = scan.spacedAllowed
              ? bits(
                      [for (var i = start; i < end; i += 2) chars[i]],
                      depth,
                      wordRuns: true,
                    ) +
                    _separatorBits +
                    _patternBits
              : double.infinity;
          if (spaced < cost) cost = spaced;
        }
        if (best[start] + cost < best[end]) best[end] = best[start] + cost;
      }
    }
    return best[n];
  }
}

/// For each pair of positions i < j, how many characters match from there:
/// the piece from s to e repeats a unit u when the entry for (s, s + u) is at
/// least e - s - u.
List<int> _commonLengths(List<_Char> chars) {
  final n = chars.length;
  final lengths = List<int>.filled((n + 1) * (n + 1), 0);
  for (var i = n - 1; i >= 0; i--) {
    for (var j = n - 1; j > i; j--) {
      if (chars[i].rune == chars[j].rune) {
        lengths[i * (n + 1) + j] = lengths[(i + 1) * (n + 1) + j + 1] + 1;
      }
    }
  }
  return lengths;
}

/// [chars] dealt into blocks of [block]: the first, third, fifth blocks, and
/// the second, fourth, sixth.
(List<_Char>, List<_Char>) _deal(List<_Char> chars, int block) {
  final even = <_Char>[];
  final odd = <_Char>[];
  for (var i = 0; i < chars.length; i++) {
    ((i ~/ block).isEven ? even : odd).add(chars[i]);
  }
  return (even, odd);
}

/// What the rules know about a piece that grows one character at a time from
/// its start. Each pattern, once broken, stays broken for longer pieces.
class _Scan {
  new(List<_Char> chars, int start)
    : _first = chars[start],
      _spacedAllowed =
          start < 1 ||
          !(chars[start - 1].isSeparator &&
              start + 1 < chars.length &&
              chars[start - 1].rune == chars[start + 1].rune);

  final _Char _first;
  final bool _spacedAllowed;
  int length = 0;
  late final _Char _second;
  _Char? _previous;

  bool _run = true;
  bool _sequence = true;
  int? _step;
  bool _numpad = true;
  (int, int)? _numpadStep;
  final _walk = StringBuffer();
  bool _isWalk = true;
  bool _digits = true;
  final _text = StringBuffer();
  int spacedLength = 0;
  final _words = [_Word(), _Word()];

  /// Whether a spaced piece may start here: not in the middle of one.
  bool get spacedAllowed => _spacedAllowed;

  void add(_Char char) {
    length++;
    final previous = _previous;
    if (length == 2) _second = char;
    if (previous != null) {
      _run = _run && char.lower == previous.lower;
      final (a, b) = (previous.lowerRune, char.lowerRune);
      if (_sequence && a != null && b != null) {
        final step = b - a;
        _sequence = (step == 1 || step == -1) && (_step ?? step) == step;
        _step = step;
      } else {
        _sequence = false;
      }
      final (p, q) = (_numpadKeys[previous.text], _numpadKeys[char.text]);
      if (_numpad && p != null && q != null) {
        final step = (q.$1 - p.$1, q.$2 - p.$2);
        _numpad =
            step.$1.abs() <= 1 &&
            step.$2.abs() <= 1 &&
            step != (0, 0) &&
            (_numpadStep ?? step) == step;
        _numpadStep = step;
      } else {
        _numpad = false;
      }
    } else {
      _numpad = _numpadKeys.containsKey(char.text);
    }
    if (_isWalk) {
      if (length > _longestWalkRunes || char.lowerRune == null) {
        _isWalk = false;
      } else {
        _walk.write(char.lower);
      }
    }
    _digits = _digits && char.type == _Class.digit;
    if (length <= 10) _text.write(char.text);
    final spacedNext = length.isOdd
        ? !char.isSeparator
        : char.isSeparator && (length == 2 || char.rune == _second.rune);
    if (spacedLength == length - 1 && spacedNext) spacedLength = length;
    for (final (index, word) in _words.indexed) {
      word.add(char, _leetReadings[index], length);
    }
    _previous = char;
  }

  /// The cheapest reading of the piece read so far, other than a repeat or a
  /// spaced piece, which need the whole password.
  double cost(_Estimator estimator, {required bool wordRuns}) {
    var cheapest = double.infinity;
    void consider(double cost) {
      if (cost < cheapest) cheapest = cost;
    }

    if (length == 1) {
      consider(estimator._charBits(_first));
      if (_first.isSeparator) consider(_separatorBits);
    }
    if (length == 2 && _first.isPartnerOf(_second)) {
      consider(estimator._charBits(_first) + _patternBits);
    }
    if (length >= 3) {
      if (_run) consider(estimator._charBits(_first) + _log2(length));
      if (_sequence || _numpad || (_isWalk && _isKeyboardWalk())) {
        consider(_sequenceBits + _log2(length));
      } else if (_isWalk) {
        _isWalk = false;
      }
      for (final word in _words) {
        final bits = word.bits(length, wordRuns: wordRuns);
        if (bits != null) consider(bits);
      }
    }
    if (length == 4 && _digits) {
      final year = int.parse(_text.toString());
      if (year >= 1900 && year <= 2099) consider(_yearBits);
    }
    if (length >= 6 && length <= 10 && _isDate(_text.toString())) {
      consider(_dateBits);
    }
    return cheapest;
  }

  bool _isKeyboardWalk() {
    final text = _walk.toString();
    final reversed = String.fromCharCodes(text.runes.toList().reversed);
    return _keyboardWalks.any(
      (walk) => walk.contains(text) || walk.contains(reversed),
    );
  }
}

/// A piece read as a word under one leetspeak reading: a common word of the
/// list (case and reversal folded), or a word-like run of at least
/// [_wordRunMinimum] letters in one case pattern, where leetspeak may stand
/// for fewer letters than it leaves (it decorates a word, it does not replace
/// it).
class _Word {
  bool _letters = true;
  int _substitutions = 0;
  int _uppers = 0;
  bool _firstUpper = false;
  final _folded = StringBuffer();

  void add(_Char char, Map<String, String> leet, int length) {
    if (!_letters) return;
    final letter = leet[char.text];
    if (letter != null) {
      _substitutions++;
      if (length <= longestCommonPasswordRunes) _folded.write(letter);
      return;
    }
    if (!char.isLetter) {
      _letters = false;
      return;
    }
    if (char.isUpper) {
      _uppers++;
      if (length == 1) _firstUpper = true;
    }
    if (length <= longestCommonPasswordRunes) _folded.write(char.lower);
  }

  /// The cheapest word reading: 0 bits of case for lower case, 1 for upper
  /// case or a capital first letter (a leetspeak character counts as lower
  /// case), log2 of the length plus 1 for any other mix. A word-like run is
  /// read only when [wordRuns].
  double? bits(int length, {required bool wordRuns}) {
    if (!_letters) return null;
    final leetBits = _substitutions > 0 ? 1.0 : 0.0;
    final caseBits = _uppers == 0
        ? 0.0
        : (_uppers == length || (_firstUpper && _uppers == 1))
        ? 1.0
        : null;
    double? cheapest;
    if (length <= longestCommonPasswordRunes) {
      final common = _commonBits(_folded.toString());
      if (common != null) {
        cheapest = common + (caseBits ?? _log2(length) + 1) + leetBits;
      }
    }
    if (wordRuns &&
        caseBits != null &&
        length >= _wordRunMinimum &&
        _substitutions * 2 < length) {
      final run = _wordLetterBits * length + caseBits + leetBits;
      if (cheapest == null || run < cheapest) cheapest = run;
    }
    return cheapest;
  }
}

/// log2 of the rank of a common word plus one, read forwards or (one bit
/// more) backwards.
double? _commonBits(String text) {
  final forwards = commonPasswordRanks[text];
  if (forwards != null) return _log2(forwards + 1);
  final backwards =
      commonPasswordRanks[String.fromCharCodes(text.runes.toList().reversed)];
  return backwards == null ? null : _log2(backwards + 1) + 1;
}

/// Six or eight digits, or three groups of digits with one separator, that
/// read as a date in a common order.
bool _isDate(String text) {
  final grouped = _groupedDate.firstMatch(text);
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
  if (!_onlyDigits.hasMatch(text)) return false;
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
