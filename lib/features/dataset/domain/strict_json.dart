// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';

/// The text is not JSON that the dataset code accepts.
final class StrictJsonException implements Exception {
  /// Creates the exception for the problem found at byte or character
  /// [offset] of the input.
  const new(this.message, [this.offset]);

  /// What is wrong, in English, for logs and tests.
  final String message;

  /// Where in the text the problem was found, if known.
  final int? offset;

  @override
  String toString() =>
      'StrictJsonException: $message${offset == null ? '' : ' at $offset'}';
}

/// Parses JSON as strictly as `zadrya_data.strict_json` in Zadrya/Data, and a
/// little more, so that a dataset that is hashed, signed and read by two
/// implementations has one meaning (Zadrya/Data ADR 3, "Same order, same
/// strictness").
///
/// `jsonDecode` keeps the last value of a repeated key and reads `1e999` as
/// infinity. This parser accepts RFC 8259 only and refuses:
/// - bytes that are not UTF-8, and a byte order mark;
/// - a key repeated in one object;
/// - `NaN`, `Infinity` and every other non-JSON token;
/// - a number that is not finite as a double, and an integer outside
///   ±(2^53 - 1), which other parsers round;
/// - a lone UTF-16 surrogate in an escape (`"\ud800"`), which is not text;
/// - control characters inside strings, and anything after the value;
/// - nesting deeper than [maxDepth].
///
/// Objects become `Map<String, Object?>` in document order, arrays
/// `List<Object?>`, numbers `int` (no fraction or exponent) or `double`.
Object? parseStrictJson(List<int> bytes, {int maxDepth = 512}) {
  // Dart's UTF-8 decoder drops a leading byte order mark: check the bytes.
  if (bytes.length >= 3 &&
      bytes[0] == 0xEF &&
      bytes[1] == 0xBB &&
      bytes[2] == 0xBF) {
    throw const StrictJsonException('a byte order mark', 0);
  }
  final String text;
  try {
    text = const Utf8Decoder().convert(bytes);
  } on FormatException catch (error) {
    throw StrictJsonException('not UTF-8 text', error.offset);
  }
  return parseStrictJsonText(text, maxDepth: maxDepth);
}

/// Parses JSON [text] with the rules of [parseStrictJson].
Object? parseStrictJsonText(String text, {int maxDepth = 512}) =>
    _Parser(text, maxDepth).parseDocument();

/// Largest integer that a double represents exactly with all smaller ones.
const maxSafeInteger = 9007199254740991;

final class _Parser {
  new(this._text, this._maxDepth);

  final String _text;
  final int _maxDepth;
  var _at = 0;
  var _depth = 0;

  static final _number = RegExp(
    r'-?(?:0|[1-9][0-9]*)(\.[0-9]+)?([eE][+-]?[0-9]+)?',
  );

  static final _hex = RegExp(r'^[0-9a-fA-F]{4}$');

  Never _fail(String message, [int? at]) =>
      throw StrictJsonException(message, at ?? _at);

  Object? parseDocument() {
    if (_text.startsWith('\uFEFF')) _fail('a byte order mark', 0);
    _skipSpace();
    final value = _value();
    _skipSpace();
    if (_at != _text.length) _fail('content after the JSON value');
    return value;
  }

  void _skipSpace() {
    while (_at < _text.length) {
      final c = _text.codeUnitAt(_at);
      if (c != 0x20 && c != 0x09 && c != 0x0A && c != 0x0D) return;
      _at++;
    }
  }

  Object? _value() {
    if (_at >= _text.length) _fail('unexpected end of the text');
    final c = _text.codeUnitAt(_at);
    switch (c) {
      case 0x7B: // {
        return _nested(_object);
      case 0x5B: // [
        return _nested(_array);
      case 0x22: // "
        return _string();
      case 0x74: // t
        return _literal('true', true);
      case 0x66: // f
        return _literal('false', false);
      case 0x6E: // n
        return _literal('null', null);
      default:
        if (c == 0x2D || (c >= 0x30 && c <= 0x39)) return _numberValue();
        _fail('unexpected character "${String.fromCharCode(c)}"');
    }
  }

  Object? _nested(Object? Function() parse) {
    if (++_depth > _maxDepth) _fail('the document is nested too deeply');
    final value = parse();
    _depth--;
    return value;
  }

  Object? _literal(String word, Object? value) {
    if (!_text.startsWith(word, _at)) _fail('not a JSON token');
    _at += word.length;
    return value;
  }

  Map<String, Object?> _object() {
    final start = _at;
    _at++; // {
    final object = <String, Object?>{};
    _skipSpace();
    if (_peek(0x7D)) {
      _at++;
      return object;
    }
    while (true) {
      _skipSpace();
      if (!_peek(0x22)) _fail('an object key must be a string');
      final keyAt = _at;
      final key = _string();
      if (object.containsKey(key)) {
        _fail('the key "$key" appears twice in one object', keyAt);
      }
      _skipSpace();
      if (!_peek(0x3A)) _fail('expected ":"');
      _at++;
      _skipSpace();
      object[key] = _value();
      _skipSpace();
      if (_peek(0x2C)) {
        _at++;
        continue;
      }
      if (_peek(0x7D)) {
        _at++;
        return object;
      }
      _fail('expected "," or "}" in the object that starts at $start');
    }
  }

  List<Object?> _array() {
    _at++; // [
    final array = <Object?>[];
    _skipSpace();
    if (_peek(0x5D)) {
      _at++;
      return array;
    }
    while (true) {
      _skipSpace();
      array.add(_value());
      _skipSpace();
      if (_peek(0x2C)) {
        _at++;
        continue;
      }
      if (_peek(0x5D)) {
        _at++;
        return array;
      }
      _fail('expected "," or "]"');
    }
  }

  bool _peek(int c) => _at < _text.length && _text.codeUnitAt(_at) == c;

  String _string() {
    _at++; // opening quote
    final buffer = StringBuffer();
    var runStart = _at;
    while (true) {
      if (_at >= _text.length) _fail('unterminated string');
      final c = _text.codeUnitAt(_at);
      if (c == 0x22) {
        buffer.write(_text.substring(runStart, _at));
        _at++;
        final value = buffer.toString();
        _checkSurrogates(value);
        return value;
      }
      if (c < 0x20) _fail('a control character inside a string');
      if (c == 0x5C) {
        buffer.write(_text.substring(runStart, _at));
        _at++;
        buffer.writeCharCode(_escape());
        runStart = _at;
        continue;
      }
      _at++;
    }
  }

  int _escape() {
    if (_at >= _text.length) _fail('unterminated escape');
    final c = _text.codeUnitAt(_at++);
    switch (c) {
      case 0x22:
      case 0x5C:
      case 0x2F:
        return c;
      case 0x62:
        return 0x08;
      case 0x66:
        return 0x0C;
      case 0x6E:
        return 0x0A;
      case 0x72:
        return 0x0D;
      case 0x74:
        return 0x09;
      case 0x75:
        if (_at + 4 > _text.length) _fail(r'a short \u escape');
        final hex = _text.substring(_at, _at + 4);
        if (!_hex.hasMatch(hex)) {
          _fail(r'a \u escape that is not hexadecimal');
        }
        _at += 4;
        return int.parse(hex, radix: 16);
      default:
        _fail('an invalid escape', _at - 1);
    }
  }

  /// Escapes can spell half of a surrogate pair, which is not text: refused.
  void _checkSurrogates(String value) {
    for (var i = 0; i < value.length; i++) {
      final unit = value.codeUnitAt(i);
      if (unit >= 0xD800 && unit <= 0xDBFF) {
        final next = i + 1 < value.length ? value.codeUnitAt(i + 1) : 0;
        if (next < 0xDC00 || next > 0xDFFF) _fail('a lone surrogate');
        i++;
      } else if (unit >= 0xDC00 && unit <= 0xDFFF) {
        _fail('a lone surrogate');
      }
    }
  }

  num _numberValue() {
    final match = _number.matchAsPrefix(_text, _at);
    if (match == null) _fail('not a JSON number');
    final literal = match.group(0)!;
    final start = _at;
    _at = match.end;
    if (match.group(1) == null && match.group(2) == null) {
      final digits = literal.startsWith('-')
          ? literal.length - 1
          : literal.length;
      final value = digits > 16 ? null : int.parse(literal);
      if (value == null || value.abs() > maxSafeInteger) {
        _fail(
          'the integer $literal is outside the safe range of a double',
          start,
        );
      }
      return value;
    }
    final value = double.parse(literal);
    if (!value.isFinite) _fail('the number $literal is out of range', start);
    return value;
  }
}
