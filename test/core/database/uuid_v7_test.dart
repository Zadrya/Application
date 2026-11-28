// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/core/database/uuid_v7.dart';

/// Returns the bytes it was given, in order, then zeros.
final class _ScriptedRandom implements Random {
  new(this._values);

  final List<int> _values;
  var _next = 0;

  @override
  int nextInt(int max) => _next < _values.length ? _values[_next++] % max : 0;

  @override
  bool nextBool() => throw UnimplementedError();

  @override
  double nextDouble() => throw UnimplementedError();
}

void main() {
  group('UuidV7', () {
    test('matches the reference layout of RFC 9562, appendix A.6', () {
      // RFC 9562 A.6: unix_ts_ms 0x017F22E279B0 (Tuesday, February 22, 2022
      // 2:22:22.00 PM GMT-05:00), rand_a 0xCC3, rand_b 0x18C4DC0C0C07398F,
      // giving 017f22e2-79b0-7cc3-98c4-dc0c0c07398f.
      final generator = UuidV7(
        clock: () => DateTime.fromMillisecondsSinceEpoch(0x017F22E279B0),
        random: _ScriptedRandom([
          0x0c, 0xc3, // rand_a, the version nibble replaces the high bits
          0x18, 0xc4, 0xdc, 0x0c, 0x0c, 0x07, 0x39, 0x8f, // rand_b
        ]),
      );
      expect(generator.next(), '017f22e2-79b0-7cc3-98c4-dc0c0c07398f');
    });

    test('produces canonical, distinct identifiers', () {
      final generator = UuidV7();
      final ids = {for (var i = 0; i < 1000; i++) generator.next()};
      expect(ids, hasLength(1000));
      for (final id in ids) {
        expect(id, matches(UuidV7.pattern));
        expect(id, hasLength(36));
      }
    });

    test('sorts by creation time', () {
      var now = DateTime.utc(2026, 11, 28, 12);
      final generator = UuidV7(clock: () => now);
      final earlier = generator.next();
      now = now.add(const Duration(milliseconds: 1));
      final later = generator.next();
      expect(earlier.compareTo(later), lessThan(0));
    });

    test('round-trips its timestamp', () {
      final time = DateTime.utc(2026, 11, 28, 23, 59, 59, 999);
      final id = UuidV7(clock: () => time).next();
      expect(UuidV7.timestampOf(id), time);
    });

    test('rejects text that is not a canonical UUIDv7', () {
      for (final bad in [
        '',
        '017f22e2-79b0-4cc3-98c4-dc0c0c07398f', // version 4
        '017f22e2-79b0-7cc3-c8c4-dc0c0c07398f', // wrong variant
        '017F22E2-79B0-7CC3-98C4-DC0C0C07398F', // upper case
      ]) {
        expect(() => UuidV7.timestampOf(bad), throwsFormatException);
      }
    });

    test('refuses a clock before 1970', () {
      final generator = UuidV7(clock: () => DateTime.utc(1969, 12, 31));
      expect(generator.next, throwsStateError);
    });
  });
}
