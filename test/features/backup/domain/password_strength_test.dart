// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/features/backup/domain/common_passwords.dart';
import 'package:zadrya/features/backup/domain/password_strength.dart';

/// The reference cases (test/fixtures/README.md).
final Map<String, Object?> fixture = jsonDecode(
  File('test/fixtures/backup/password_strength.json').readAsStringSync(),
) as Map<String, Object?>;

List<Map<String, Object?>> casesOf(String section) => [
  for (final raw
      in (fixture[section]! as Map<String, Object?>)['cases']! as List<Object?>)
    raw! as Map<String, Object?>,
];

String passwordOf(Map<String, Object?> entry) {
  final repeat = entry['password_repeat'] as Map<String, Object?>?;
  if (repeat != null) {
    return (repeat['unit']! as String) * (repeat['times']! as int);
  }
  return entry['password']! as String;
}

void main() {
  group('passwordMeetsMinimum reference cases', () {
    for (final entry in casesOf('minimum')) {
      test('${entry['name']} (${entry['source']})', () {
        final password = passwordOf(entry);
        expect(password.runes.length, entry['runes']);
        expect(passwordMeetsMinimum(password), entry['expect']);
      });
    }
  });

  group('estimatePasswordStrength reference cases', () {
    for (final entry in casesOf('levels')) {
      test('${entry['name']} (${entry['source']})', () {
        expect(
          estimatePasswordStrength(passwordOf(entry)).name,
          entry['expect'],
        );
      });
    }
  });

  group('estimatePasswordBits reference cases', () {
    for (final entry in casesOf('bits')) {
      test('${entry['name']} (${entry['source']})', () {
        expect(
          estimatePasswordBits(passwordOf(entry)),
          closeTo(
            (entry['expect']! as num).toDouble(),
            (entry['tolerance']! as num).toDouble(),
          ),
        );
      });
    }
  });

  group('strengthForBits reference cases', () {
    for (final entry in casesOf('thresholds')) {
      test('${entry['name']} (${entry['source']})', () {
        expect(
          strengthForBits((entry['bits']! as num).toDouble()).name,
          entry['expect'],
        );
      });
    }
  });

  group('the rule', () {
    test('a password below the minimum is too short whatever its variety', () {
      for (final password in [
        '',
        'a',
        r'kT4$vN8!p',
        'Zz9!Yy8@Xx'.substring(1),
      ]) {
        expect(estimatePasswordStrength(password), PasswordStrength.tooShort);
      }
    });

    test('the levels are ordered weakest first', () {
      expect(PasswordStrength.values, [
        PasswordStrength.tooShort,
        PasswordStrength.weak,
        PasswordStrength.fair,
        PasswordStrength.strong,
        PasswordStrength.veryStrong,
      ]);
      expect(fairBits < strongBits && strongBits < veryStrongBits, isTrue);
    });

    test('runes after the analyzed ones earn nothing', () {
      const random = r'kT4$vN8!pL2@rB6^G7#kP2!vQz9$Lm4&Xw8@';
      final long = random * 4;
      expect(long.runes.length, greaterThan(analyzedRunes));
      expect(
        estimatePasswordBits(long),
        estimatePasswordBits(
          String.fromCharCodes(long.runes.take(analyzedRunes)),
        ),
      );
    });

    test('a common word never costs more than the same letters unknown', () {
      for (final word in commonPasswords.where((w) => w.runes.length >= 4)) {
        expect(
          estimatePasswordBits(word),
          lessThanOrEqualTo(2.0 * word.runes.length),
          reason: word,
        );
      }
    });

    test('every common password padded to ten runes is weak', () {
      for (final word in commonPasswords) {
        final padded = word.runes.length >= 10
            ? word
            : '${word}1234567890'.substring(
                0,
                10 + word.length - word.runes.length,
              );
        expect(
          estimatePasswordStrength(padded),
          PasswordStrength.weak,
          reason: padded,
        );
      }
    });

    test('dates in every common order are penalized', () {
      for (final date in [
        '12051990',
        '05121990',
        '19900512',
        '120590',
        '900512',
        '12-05-1990',
        '1990.05.12',
        '5/12/90',
        '12 05 1990',
      ]) {
        expect(estimatePasswordBits(date), lessThan(17), reason: date);
      }
    });

    test('digits that are not a date are not read as one', () {
      for (final digits in [
        '48273619',
        '33-44-5555',
        '1990-13-45',
        '2/3/123',
      ]) {
        expect(
          estimatePasswordBits(digits),
          greaterThan(estimatePasswordBits('19900512')),
          reason: digits,
        );
      }
    });

    test('letters of other scripts and emoji never crash', () {
      for (final password in [
        'Ελληνικά-κωδικός',
        'ǅungla ǈubav ǋovi',
        'İstanbul ışık',
        'straße groß',
        '日本語のパスワードです',
        'كلمة السر هنا',
        '👍🏽👍🏿🏳️‍🌈🇪🇸',
        String.fromCharCodes([0x65, for (var c = 0x301; c <= 0x309; c++) c]),
        '\udc00\ud800abc\ud83d',
      ]) {
        expect(estimatePasswordBits(password), isNonNegative, reason: password);
        expect(estimatePasswordBits(password).isFinite, isTrue);
      }
    });
  });

  group('the common password list', () {
    test('has at most 200 entries, each once', () {
      expect(commonPasswords.length, lessThanOrEqualTo(200));
      expect(commonPasswords.toSet().length, commonPasswords.length);
    });

    test('holds lower case words of at least 3 runes', () {
      for (final word in commonPasswords) {
        expect(word, word.toLowerCase());
        expect(word.runes.length, greaterThanOrEqualTo(3), reason: word);
        expect(RegExp(r'[0-9@$!|+]').hasMatch(word), isFalse, reason: word);
      }
    });
  });
}
