// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/features/dataset/domain/strict_json.dart';

/// Reference cases: `zadrya_data.strict_json` and its tests in Zadrya/Data
/// (repeated keys, NaN and Infinity, 1e999, integers beyond 2^53 - 1, deep
/// nesting), RFC 8259, and the lone surrogates that Zadrya/Data ADR 3 asks
/// the app to refuse.
void main() {
  Object? parse(String text) => parseStrictJson(utf8.encode(text));

  group('accepts', () {
    test('every JSON type, keeping order and number types', () {
      final value = parse(
        ' {"b": [1, -2, 0.5, 1e2, -0, true, false, null], "a": "x\\u00e9\\n"}\r\n',
      );
      expect(value, {
        'b': [1, -2, 0.5, 100.0, 0, true, false, null],
        'a': 'xé\n',
      });
      final map = value! as Map<String, Object?>;
      expect(map.keys, ['b', 'a']);
      final list = map['b']! as List<Object?>;
      expect(list[0], isA<int>());
      expect(list[3], isA<double>());
    });

    test('the largest safe integers and a surrogate pair', () {
      expect(parse('[9007199254740991, -9007199254740991]'), [
        maxSafeInteger,
        -maxSafeInteger,
      ]);
      expect(parse(r'"\ud83d\ude00"'), '😀');
      expect(parse('"😀"'), '😀');
    });

    test('every escape', () {
      expect(parse(r'"\"\\\/\b\f\n\r\tA"'), '"\\/\b\f\n\r\tA');
    });

    test('nesting up to the limit', () {
      expect(parseStrictJsonText('[[[]]]', maxDepth: 3), [
        [<Object?>[]],
      ]);
    });

    test('empty containers', () {
      expect(parse('{ }'), <String, Object?>{});
      expect(parse('[ ]'), <Object?>[]);
    });
  });

  group('refuses', () {
    final cases = {
      'a repeated key': '{"a": 1, "a": 1}',
      'a repeated key spelled with an escape': r'{"a": 1, "\u0061": 2}',
      'NaN': '[NaN]',
      'Infinity': '[Infinity]',
      '-Infinity': '[-Infinity]',
      'a number out of range': '[1e999]',
      'a negative number out of range': '[-1e999]',
      'an integer above 2^53 - 1': '[9007199254740992]',
      'an integer below -(2^53 - 1)': '[-9007199254740992]',
      'an integer with many digits': '[${'9' * 5000}]',
      'a lone high surrogate': r'"\ud800"',
      'a lone low surrogate': r'"\udc00"',
      'a high surrogate followed by text': r'"\ud800x"',
      'a control character in a string': '"a\tb"',
      'a line feed in a string': '"a\nb"',
      'an invalid escape': r'"\x"',
      'a short unicode escape': r'"\u12"',
      'a unicode escape that is not hexadecimal': r'"\u12g4"',
      'an unterminated string': '"abc',
      'an unterminated escape': r'"abc\',
      'a leading zero': '[01]',
      'a leading plus': '[+1]',
      'a bare fraction': '[.5]',
      'a trailing dot': '[1.]',
      'an empty exponent': '[1e]',
      'a hexadecimal number': '[0x10]',
      'a single quote string': "['a']",
      'a trailing comma in an array': '[1,]',
      'a trailing comma in an object': '{"a": 1,}',
      'a missing colon': '{"a" 1}',
      'a key that is not a string': '{a: 1}',
      'a missing comma': '[1 2]',
      'an unclosed object': '{"a": 1',
      'an unclosed array': '[1',
      'content after the value': '{} {}',
      'a comment': '[1] // no',
      'an empty text': '',
      'only whitespace': ' \n',
      'a misspelled literal': '[tru]',
      'a capitalized literal': '[True]',
      'a non-breaking space as whitespace': '[1,\u00a02]',
      'a byte order mark': '\uFEFF{}',
    };
    for (final MapEntry(key: name, value: text) in cases.entries) {
      test(name, () {
        expect(() => parse(text), throwsA(isA<StrictJsonException>()));
      });
    }

    test('nesting deeper than the limit', () {
      expect(
        () => parseStrictJsonText('[[[[]]]]', maxDepth: 3),
        throwsA(isA<StrictJsonException>()),
      );
      expect(
        () => parse('${'[' * 600}${']' * 600}'),
        throwsA(isA<StrictJsonException>()),
      );
    });

    test('bytes that are not UTF-8', () {
      expect(
        () => parseStrictJson([0x22, 0xC3, 0x28, 0x22]),
        throwsA(
          isA<StrictJsonException>().having(
            (e) => e.message,
            'message',
            'not UTF-8 text',
          ),
        ),
      );
    });

    test('with the reason and the place', () {
      expect(
        () => parse('{"a": 1, "a": 2}'),
        throwsA(
          isA<StrictJsonException>()
              .having((e) => e.offset, 'offset', 9)
              .having((e) => '$e', 'text', contains('appears twice')),
        ),
      );
      expect(
        const StrictJsonException('x').toString(),
        'StrictJsonException: x',
      );
    });
  });
}
