// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/features/dataset/domain/models/substance_dataset.dart';
import 'package:zadrya/features/substances/domain/dose/dose_classification.dart';
import 'package:zadrya/features/substances/domain/dose/dose_table.dart';

/// The reference cases (test/fixtures/README.md).
final Map<String, Object?> fixture = jsonDecode(
  File('test/fixtures/substances/dose_table.json').readAsStringSync(),
) as Map<String, Object?>;

DoseClass doseClass(Object? name) =>
    DoseClass.values.firstWhere((value) => value.name == name);

DoseRow row(Map<String, Object?> json) {
  final classes = (json['classes']! as List<Object?>).map(doseClass).toList();
  return DoseRow(
    lowest: classes.first,
    highest: classes.last,
    from: json['from'] as num?,
    to: json['to'] as num?,
  );
}

/// Checks that every dose in each row classifies as the row says: its
/// start, its middle and just below its end.
void expectAgreesWithClassifier(Dose dose, DoseTable table) {
  for (final row in table.rows) {
    final start = row.from ?? 0;
    final end = row.to ?? start * 2 + 1;
    for (final amount in [
      start,
      (start + end) / 2,
      end - (end - start) / 1e6,
    ]) {
      final result = classifyDose(
        ranges: dose,
        amount: amount.toDouble(),
        units: dose.units,
      );
      expect(result, isA<ClassifiedDose>());
      result as ClassifiedDose;
      expect(result.highest, row.highest, reason: '$row at $amount');
      expect(
        result.lowest,
        row.from == null ? isIn(DoseClass.values) : row.lowest,
        reason: '$row at $amount',
      );
    }
    if (row.from == null) {
      // Below the lowest known boundary the threshold class is not known.
      final result = classifyDose(
        ranges: dose,
        amount: 0,
        units: dose.units,
      ) as ClassifiedDose;
      expect(result.lowest, DoseClass.belowThreshold);
      expect(result.highest, row.highest);
    }
  }
}

void main() {
  group('doseTable', () {
    for (final raw in fixture['cases']! as List<Object?>) {
      final entry = raw! as Map<String, Object?>;
      test('${entry['name']} (${entry['source']})', () {
        final rangesJson = entry['ranges'] as Map<String, Object?>?;
        final dose = rangesJson == null ? null : Dose.fromJson(rangesJson);
        final table = doseTable(dose);
        final expected = entry['expect']! as Map<String, Object?>;
        if (expected['unavailable'] case final String reason) {
          expect(table.rows, isEmpty);
          expect(table.unavailable?.name, reason);
        } else {
          expect(table.unavailable, isNull);
          expect(table.rows, [
            for (final r in expected['rows']! as List<Object?>)
              row(r! as Map<String, Object?>),
          ]);
          expectAgreesWithClassifier(dose!, table);
        }
      });
    }

    test('agrees with classifyDose on every route of the bundled dataset', () {
      final json = jsonDecode(
        File('assets/dataset/substances.json').readAsStringSync(),
      ) as Map<String, Object?>;
      var tables = 0;
      for (final substance in json['substances']! as List<Object?>) {
        final roas = (substance! as Map<String, Object?>)['roas'];
        for (final roa in (roas as List<Object?>?) ?? const []) {
          final doseJson = (roa! as Map<String, Object?>)['dose'];
          if (doseJson == null) continue;
          final dose = Dose.fromJson(doseJson as Map<String, Object?>);
          final table = doseTable(dose);
          if (table.rows.isEmpty) continue;
          tables++;
          expectAgreesWithClassifier(dose, table);
          // Rows follow each other without gaps or overlaps (a class left
          // out between two rows is empty), and only the last is open.
          for (var i = 1; i < table.rows.length; i++) {
            expect(table.rows[i].from, table.rows[i - 1].to);
            expect(
              table.rows[i].lowest.index,
              greaterThan(table.rows[i - 1].highest.index),
            );
          }
          expect(table.rows.last.to, isNull);
          expect(table.rows.last.highest, DoseClass.heavy);
        }
      }
      expect(tables, greaterThan(300));
    });

    test('a row is never below the threshold class, nor reversed', () {
      expect(
        () => DoseRow(
          lowest: DoseClass.belowThreshold,
          highest: DoseClass.threshold,
          from: null,
          to: 1,
        ),
        throwsArgumentError,
      );
      expect(
        () => DoseRow(
          lowest: DoseClass.light,
          highest: DoseClass.threshold,
          from: 1,
          to: 2,
        ),
        throwsArgumentError,
      );
    });
  });
}
