// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/features/dataset/domain/semantic_version.dart';

/// Reference cases: the "semver" definition of the Zadrya/Data schemas
/// (MAJOR.MINOR.PATCH, ASCII digits, no leading zeros, nothing else), and
/// Zadrya/Data ADR 3: versions compare component by component as integers.
void main() {
  group('SemanticVersion.parse', () {
    test('reads the three components', () {
      final version = SemanticVersion.parse('1.20.300');
      expect((version.major, version.minor, version.patch), (1, 20, 300));
      expect(version.toString(), '1.20.300');
    });

    for (final text in [
      '',
      '1',
      '1.0',
      '1.0.0.0',
      '01.0.0',
      '1.00.0',
      '1.0.00',
      'v1.0.0',
      '1.0.0-rc.1',
      '1.0.0+build',
      ' 1.0.0',
      '1.0.0 ',
      '1.0.0\n',
      '1.-1.0',
      '1.a.0',
      '١.٠.٠',
      '9007199254740992.0.0',
    ]) {
      test('refuses "${text.replaceAll('\n', r'\n')}"', () {
        expect(() => SemanticVersion.parse(text), throwsFormatException);
        expect(SemanticVersion.tryParse(text), isNull);
      });
    }
  });

  group('comparison', () {
    SemanticVersion v(String text) => SemanticVersion.parse(text);

    test('is numeric, never textual', () {
      expect(v('1.10.0') > v('1.9.0'), isTrue);
      expect(v('10.0.0') > v('9.9.9'), isTrue);
      expect(v('1.0.10') > v('1.0.9'), isTrue);
    });

    test('orders major, then minor, then patch', () {
      final sorted = [v('2.0.0'), v('1.0.1'), v('1.1.0'), v('1.0.0')]..sort();
      expect(sorted.map((e) => '$e'), ['1.0.0', '1.0.1', '1.1.0', '2.0.0']);
    });

    test('has value equality', () {
      expect(v('1.2.3'), v('1.2.3'));
      expect(v('1.2.3').hashCode, v('1.2.3').hashCode);
      expect(v('1.2.3') == v('1.2.4'), isFalse);
      expect(v('1.2.3') <= v('1.2.3'), isTrue);
      expect(v('1.2.3') >= v('1.2.3'), isTrue);
      expect(v('1.2.3') < v('1.2.4'), isTrue);
    });
  });
}
