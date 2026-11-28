// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/core/security/database_key.dart';

/// A generator that always returns the same value, to check the key is built
/// from the generator's output.
final class _ConstantRandom implements Random {
  new(this.value);

  final int value;

  @override
  int nextInt(int max) => value % max;

  @override
  bool nextBool() => throw UnimplementedError();

  @override
  double nextDouble() => throw UnimplementedError();
}

void main() {
  group('DatabaseKey', () {
    test('is 256 bits', () {
      expect(DatabaseKey.lengthInBytes * 8, 256);
      expect(DatabaseKey.generate().bytes, hasLength(32));
    });

    test('rejects any other length', () {
      expect(() => DatabaseKey(List.filled(31, 0)), throwsArgumentError);
      expect(() => DatabaseKey(List.filled(33, 0)), throwsArgumentError);
      expect(() => DatabaseKey(const []), throwsArgumentError);
    });

    test('generates distinct keys from the secure generator', () {
      final keys = {for (var i = 0; i < 64; i++) DatabaseKey.generate()};
      expect(keys, hasLength(64));
    });

    test('takes its bytes from the given generator', () {
      final key = DatabaseKey.generate(_ConstantRandom(0xab));
      expect(key.bytes, everyElement(0xab));
    });

    test('round-trips through hexadecimal', () {
      final key = DatabaseKey.generate();
      final hex = key.toHex();
      expect(hex, matches(RegExp(r'^[0-9a-f]{64}$')));
      expect(DatabaseKey.fromHex(hex), key);
      expect(DatabaseKey.fromHex(hex.toUpperCase()), key);
    });

    test('encodes a known key as documented hexadecimal', () {
      final key = DatabaseKey(List<int>.generate(32, (i) => i));
      expect(
        key.toHex(),
        '000102030405060708090a0b0c0d0e0f'
        '101112131415161718191a1b1c1d1e1f',
      );
    });

    test('rejects malformed hexadecimal without echoing it', () {
      for (final bad in [
        '',
        'zz' * 32,
        'ab' * 31,
        'ab' * 33,
        ' ${'ab' * 32}',
      ]) {
        expect(
          () => DatabaseKey.fromHex(bad),
          throwsA(
            isA<FormatException>().having(
              (e) => e.message,
              'message',
              isNot(contains('abab')),
            ),
          ),
        );
      }
    });

    test('copies its input and its output', () {
      final input = List<int>.filled(32, 7);
      final key = DatabaseKey(input);
      input[0] = 8;
      key.bytes[1] = 9;
      expect(key.bytes, everyElement(7));
    });

    test('compares by value', () {
      final a = DatabaseKey(List.filled(32, 1));
      final b = DatabaseKey(List.filled(32, 1));
      final c = DatabaseKey([...List.filled(31, 1), 2]);
      expect(a, b);
      expect(a.hashCode, b.hashCode);
      expect(a, isNot(c));
    });

    test('has a hash code that does not depend on the bytes', () {
      final keys = [for (var i = 0; i < 8; i++) DatabaseKey.generate()];
      expect(keys.map((k) => k.hashCode).toSet(), hasLength(1));
    });

    test('never shows its bytes in toString', () {
      final key = DatabaseKey(List.filled(32, 0xab));
      expect(key.toString(), isNot(contains('ab' * 2)));
      expect(key.toString(), contains('redacted'));
    });
  });
}
