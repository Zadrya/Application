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
/// password uses, a character and its case or shift partner, a run of such
/// pairs, a run of one character, a sequence, keyboard walk or numpad line, a
/// year or a date, a common word (case and leetspeak folded, also reversed), a
/// word-like run of letters, a separator, characters spaced by a separator
/// unit of 1 or 2 runes, or a repeated unit. The estimate is the cheapest way
/// to cut the whole password, or to deal it into alternate blocks or three
/// ways, estimated apart, so it is never more than any one reading.
///
/// A lone surrogate counts as U+FFFD, the character UTF-8 encodes it as: the
/// key is derived from those bytes (ADR 0039), so different lone surrogates
/// are one character to an attacker.
double estimatePasswordBits(String password) {
  final chars = [
    for (final rune in password.runes.take(analyzedRunes))
      _Char(rune >= 0xd800 && rune <= 0xdfff ? 0xfffd : rune),
  ];
  final estimator = _Estimator(_poolBits(chars));
  return math.min(
    estimator.bits(chars, 0, wordRuns: true),
    estimator._thirdsBits(chars),
  );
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

/// The divisors from 2 to half of each length a piece can have: the unit
/// lengths a repeat can have.
final List<List<int>> _divisors = [
  for (var length = 0; length <= analyzedRunes; length++)
    [
      for (var unit = 2; unit <= length ~/ 2; unit++)
        if (length % unit == 0) unit,
    ],
];

/// A year from 1900 to 2099.
final double _yearBits = _log2(200);

/// A day of a century.
final double _dateBits = _log2(366 * 100);

/// The separators a date may use between its groups.
const _dateSeparators = {'-', '/', '.', ' '};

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

/// Every keyboard walk forwards and backwards, as runes.
final List<List<int>> _walkRunes = [
  for (final walk in _keyboardWalks) ...[
    walk.runes.toList(),
    walk.runes.toList().reversed.toList(),
  ],
];

/// Where each rune stands in the walks: walk index and position.
final Map<int, List<(int, int)>> _walkPlaces = () {
  final places = <int, List<(int, int)>>{};
  for (final (walk, runes) in _walkRunes.indexed) {
    for (final (position, rune) in runes.indexed) {
      (places[rune] ??= []).add((walk, position));
    }
  }
  return places;
}();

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

  /// The one rune of [lower], or null when lower case has more than one.
  late final int? lowerRune = lower.runes.length == 1
      ? lower.runes.single
      : null;

  late final bool isSeparator = _separators.contains(text);

  /// The key's row and column on the numpad, for a digit.
  late final (int, int)? numpad = _numpadKeys[text];

  /// The letter this character stands for in each leetspeak reading.
  late final List<String?> leet = [
    for (final reading in _leetReadings) reading[text],
  ];

  bool get isLetter => type == _Class.lower || type == _Class.upper;
  bool get isUpper => type == _Class.upper;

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
    final cut = _cuts(chars, depth, wordRuns: wordRuns).last;
    return _known[key] = math.min(cut, _dealBits(chars, depth));
  }

  /// The whole password dealt three ways, one character at a time
  /// (`Qq1Ww2Ee3`): each third estimated apart like the halves of a deal,
  /// plus log2(3) for the deal. Tried on the whole password only.
  double _thirdsBits(List<_Char> chars) {
    if (chars.length < 6) return double.infinity;
    var cost = _log2(3);
    for (var offset = 0; offset < 3; offset++) {
      cost += bits(
        [for (var i = offset; i < chars.length; i += 3) chars[i]],
        1,
        wordRuns: false,
      );
    }
    return cost;
  }

  /// The cheapest deal of [chars] into alternate blocks, each half estimated
  /// apart and not read as word-like runs; infinite at [_dealDepth].
  double _dealBits(List<_Char> chars, int depth) {
    var cheapest = double.infinity;
    if (depth >= _dealDepth) return cheapest;
    for (final block in depth == 0 ? _dealBlocks : const [1]) {
      if (chars.length < 4 * block) break;
      final (even, odd) = _deal(chars, block);
      final cost =
          bits(even, depth + 1, wordRuns: false) +
          bits(odd, depth + 1, wordRuns: false) +
          _patternBits;
      if (cost < cheapest) cheapest = cost;
    }
    return cheapest;
  }

  /// The characters a stretch picks ([picks]), read once: the cheapest cut of
  /// each of its prefixes, and the deals of all of them.
  _Stretch _stretch(List<_Char> picks, int depth, {required bool wordRuns}) =>
      _Stretch(
        _cuts(picks, depth, wordRuns: wordRuns),
        _dealBits(picks, depth),
      );

  double _charBits(_Char char) =>
      char.type == _Class.mark ? _markBits : poolBits;

  /// The dynamic program over the cuts: the cheapest cut of each prefix of
  /// [chars]. Every piece from each start is read as it grows, so no piece is
  /// copied.
  List<double> _cuts(List<_Char> chars, int depth, {required bool wordRuns}) {
    final n = chars.length;
    final common = _commonLengths(chars);
    final best = List<double>.filled(n + 1, double.infinity)..[0] = 0;
    // The estimate of the unit at each start and length, read once.
    final units = <int, double>{};
    for (var start = 0; start < n; start++) {
      final scan = _Scan(chars, start);
      // Characters spaced by a separator unit of 1 or 2 runes, and partner
      // pairs, each read once from the start of its stretch.
      final spaced = [
        for (final unit in const [1, 2])
          if (_spacedPicks(chars, start, unit) case final picks?)
            _stretch(picks, depth, wordRuns: true)
          else
            null,
      ];
      final firsts = _pairFirsts(chars, start);
      final paired = firsts == null
          ? null
          : _stretch(firsts, depth, wordRuns: false);
      for (var end = start + 1; end <= n; end++) {
        scan.add(chars[end - 1]);
        var cost = scan.cost(this, wordRuns: wordRuns);
        final length = end - start;
        // A unit of at least two runes repeated: the unit's estimate plus
        // the number of repeats.
        for (final unit in _divisors[length]) {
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
        // Characters spaced by one separator unit ("p.a.s.s", "p. a. s"):
        // the characters' own estimate, the unit's separators and the
        // pattern.
        for (var index = 0; index < spaced.length; index++) {
          final stretch = spaced[index];
          final step = index + 2;
          if (stretch == null || (length - 1) % step != 0) continue;
          final picks = (length - 1) ~/ step + 1;
          if (picks < 3 || picks > stretch.picks) continue;
          final spacedCost =
              stretch.bits(picks) + _separatorBits * (index + 1) + _patternBits;
          if (spacedCost < cost) cost = spacedCost;
        }
        // Consecutive partner pairs ("Qq1!Ww2@"): the first character of each
        // pair, and the pattern.
        if (paired != null &&
            length.isEven &&
            length >= 4 &&
            length ~/ 2 <= paired.picks) {
          final pairs = paired.bits(length ~/ 2) + _patternBits;
          if (pairs < cost) cost = pairs;
        }
        if (best[start] + cost < best[end]) best[end] = best[start] + cost;
      }
    }
    return best;
  }
}

/// The characters a stretch picks, read once: [cuts] holds the cheapest cut of
/// each prefix, [whole] the cheapest deal of all of them.
class _Stretch {
  new(this.cuts, this.whole);

  final List<double> cuts;
  final double whole;

  /// How many characters the stretch picks.
  int get picks => cuts.length - 1;

  /// The estimate of the first [count] characters picked; a deal is tried
  /// only on all of them.
  double bits(int count) =>
      count == picks ? math.min(cuts[count], whole) : cuts[count];
}

/// The characters picked by the spaced stretch that starts at [start] with a
/// separator unit of [unit] runes: every (unit + 1)-th character while each
/// gap is the same unit of separators and each pick is not a separator. Null
/// when fewer than 3 are picked, or when [start] is inside a longer stretch.
List<_Char>? _spacedPicks(List<_Char> chars, int start, int unit) {
  final n = chars.length;
  final step = unit + 1;
  bool gapAfter(int i) {
    if (i < 0 || i + step >= n || chars[i].isSeparator) return false;
    for (var j = 1; j <= unit; j++) {
      final gap = chars[i + j];
      if (!gap.isSeparator || gap.rune != chars[start + j].rune) return false;
    }
    return !chars[i + step].isSeparator;
  }

  if (!gapAfter(start) || gapAfter(start - step)) return null;
  final picks = [chars[start]];
  for (var i = start; gapAfter(i); i += step) {
    picks.add(chars[i + step]);
  }
  return picks.length >= 3 ? picks : null;
}

/// The first characters of the consecutive partner pairs from [start]. Null
/// when there are fewer than 2 pairs, or when [start] is inside a longer run
/// of pairs.
List<_Char>? _pairFirsts(List<_Char> chars, int start) {
  bool pairAt(int i) =>
      i >= 0 && i + 1 < chars.length && chars[i].isPartnerOf(chars[i + 1]);
  if (pairAt(start - 2)) return null;
  final firsts = [for (var i = start; pairAt(i); i += 2) chars[i]];
  return firsts.length >= 2 ? firsts : null;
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
  new(List<_Char> chars, int start) : _first = chars[start];

  final _Char _first;
  int length = 0;
  late final _Char _second;
  _Char? _previous;

  bool _run = true;
  bool _sequence = true;
  int? _step;
  bool _numpad = true;
  (int, int)? _numpadStep;

  /// The places in the walks where the piece read so far ends.
  final _places = <(int, int)>[];
  bool _digits = true;
  bool _dateLike = true;
  final _text = StringBuffer();
  final _words = [_Word(), _Word()];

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
      final (p, q) = (previous.numpad, char.numpad);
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
    final rune = char.lowerRune;
    if (length == 1) {
      if (rune != null) _places.addAll(_walkPlaces[rune] ?? const []);
    } else if (_places.isNotEmpty) {
      var kept = 0;
      for (final (walk, position) in _places) {
        final runes = _walkRunes[walk];
        if (rune != null &&
            position + 1 < runes.length &&
            runes[position + 1] == rune) {
          _places[kept++] = (walk, position + 1);
        }
      }
      _places.length = kept;
    }
    _digits = _digits && char.type == _Class.digit;
    _dateLike =
        _dateLike &&
        (char.type == _Class.digit || _dateSeparators.contains(char.text));
    if (length <= 10) _text.write(char.text);
    for (final (index, word) in _words.indexed) {
      word.add(char, char.leet[index], length);
    }
    _previous = char;
  }

  /// The cheapest reading of the piece read so far, other than a repeat, a
  /// spaced stretch or a run of pairs, which need the whole password.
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
      if (_sequence || _numpad || _places.isNotEmpty) {
        consider(_sequenceBits + _log2(length));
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
    if (_dateLike && length >= 6 && length <= 10 && _isDate(_text.toString())) {
      consider(_dateBits);
    }
    return cheapest;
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

  /// Where the folded piece stands in the common word trie, null once no
  /// common word starts with it.
  _TrieNode? _node = _commonTrie;

  void add(_Char char, String? letter, int length) {
    if (!_letters) return;
    if (letter != null) {
      _substitutions++;
      _node = _node?.follow(letter);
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
    _node = _node?.follow(char.lower);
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
    final common = _node?.bits;
    if (common != null) {
      cheapest = common + (caseBits ?? _log2(length) + 1) + leetBits;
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

/// The common words, folded to lower case, as a trie of UTF-16 code units:
/// a node's [bits] is log2 of the rank plus one of the word ending there,
/// read forwards, or one bit more read backwards.
class _TrieNode {
  final _children = <int, _TrieNode>{};
  double? bits;

  /// The node after [text], or null when no word goes on with it.
  _TrieNode? follow(String text) {
    _TrieNode? node = this;
    for (final unit in text.codeUnits) {
      node = node?._children[unit];
    }
    return node;
  }

  void add(String word, double wordBits) {
    var node = this;
    for (final unit in word.codeUnits) {
      node = node._children[unit] ??= _TrieNode();
    }
    final known = node.bits;
    node.bits = known == null ? wordBits : math.min(known, wordBits);
  }
}

final _TrieNode _commonTrie = () {
  final root = _TrieNode();
  for (final MapEntry(key: word, value: rank) in commonPasswordRanks.entries) {
    root
      ..add(word, _log2(rank + 1))
      ..add(
        String.fromCharCodes(word.runes.toList().reversed),
        _log2(rank + 1) + 1,
      );
  }
  return root;
}();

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
