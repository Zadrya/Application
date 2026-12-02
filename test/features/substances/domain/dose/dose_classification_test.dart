// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/features/dataset/domain/models/substance_dataset.dart';
import 'package:zadrya/features/substances/domain/dose/dose_classification.dart';

/// The reference cases (test/fixtures/README.md).
final Map<String, Object?> fixture = jsonDecode(
  File('test/fixtures/substances/dose_classification.json').readAsStringSync(),
) as Map<String, Object?>;

double? number(Object? value) => switch (value) {
  null => null,
  'NaN' => double.nan,
  final num n => n.toDouble(),
  _ => throw FormatException('not a number: $value'),
};

DoseClass doseClass(Object? name) =>
    DoseClass.values.firstWhere((value) => value.name == name);

void main() {
  group('classifyDose', () {
    for (final raw in fixture['cases']! as List<Object?>) {
      final entry = raw! as Map<String, Object?>;
      test('${entry['name']} (${entry['source']})', () {
        final rangesJson = entry.containsKey('ranges')
            ? entry['ranges'] as Map<String, Object?>?
            : fixture['base']! as Map<String, Object?>;
        DoseClassification classify() => classifyDose(
          ranges: rangesJson == null ? null : Dose.fromJson(rangesJson),
          amount: number(entry['amount']),
          units: entry['units']! as String,
          deviation: number(entry['deviation']),
        );
        final expected = entry['expect']! as Map<String, Object?>;
        if (expected['error'] case final String name) {
          expect(
            classify,
            throwsA(isA<ArgumentError>().having((e) => e.name, 'name', name)),
          );
        } else if (expected['unclassified'] case final String reason) {
          expect(
            classify(),
            UnclassifiedDose(
              UnclassifiedReason.values.firstWhere((r) => r.name == reason),
            ),
          );
        } else {
          expect(
            classify(),
            ClassifiedDose(
              lowest: doseClass(expected['lowest']),
              highest: doseClass(expected['highest']),
            ),
          );
        }
      });
    }
  });

  group('ClassifiedDose', () {
    test('is exact only when both ends are the same class', () {
      expect(
        ClassifiedDose(
          lowest: DoseClass.common,
          highest: DoseClass.common,
        ).isExact,
        isTrue,
      );
      expect(
        ClassifiedDose(
          lowest: DoseClass.light,
          highest: DoseClass.common,
        ).isExact,
        isFalse,
      );
    });

    test('refuses a lowest class above the highest', () {
      expect(
        () => ClassifiedDose(lowest: DoseClass.heavy, highest: DoseClass.light),
        throwsArgumentError,
      );
    });

    test('equal values have equal hash codes', () {
      final a = ClassifiedDose(
        lowest: DoseClass.light,
        highest: DoseClass.strong,
      );
      final b = ClassifiedDose(
        lowest: DoseClass.light,
        highest: DoseClass.strong,
      );
      expect(a.hashCode, b.hashCode);
      expect(
        const UnclassifiedDose(UnclassifiedReason.unknownDose).hashCode,
        const UnclassifiedDose(UnclassifiedReason.unknownDose).hashCode,
      );
      expect(a, isNot(const UnclassifiedDose(UnclassifiedReason.unknownDose)));
    });
  });
}
