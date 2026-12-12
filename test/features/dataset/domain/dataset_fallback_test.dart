// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/features/dataset/domain/dataset_fallback.dart';
import 'package:zadrya/features/dataset/domain/dataset_rejection.dart';

/// The reference cases (test/fixtures/README.md).
final Map<String, Object?> fixture = jsonDecode(
  File('test/fixtures/dataset/fallback_notice.json').readAsStringSync(),
) as Map<String, Object?>;

/// One refusal of every type, by name.
final Map<String, DatasetRejectedException> reasons = {
  'SignatureFormatException': const SignatureFormatException('m'),
  'SignatureMismatchException': const SignatureMismatchException('m'),
  'NoPinnedKeysException': const NoPinnedKeysException('m'),
  'TooManyPinnedKeysException': const TooManyPinnedKeysException('m'),
  'PinnedKeyRejectedException': const PinnedKeyRejectedException('m'),
  'ManifestFormatException': const ManifestFormatException('m'),
  'DatasetFormatException': const DatasetFormatException('m'),
  'StoredDatasetMissingException': const StoredDatasetMissingException('m'),
  'StoredDatasetUnreadableException': const StoredDatasetUnreadableException(
    'm',
  ),
  'HashMismatchException': const HashMismatchException('m'),
  'SchemaMajorUnsupportedException': const SchemaMajorUnsupportedException('m'),
  'SchemaMinorTooNewException': const SchemaMinorTooNewException('m'),
  'SchemaViolationException': SchemaViolationException('substances.json', []),
  'ManifestMismatchException': ManifestMismatchException('field', 'a', 'b'),
  'DatasetDowngradeException': const DatasetDowngradeException('m'),
  'AppTooOldException': const AppTooOldException('m'),
  'ReleaseTagMismatchException': const ReleaseTagMismatchException('m'),
};

void main() {
  final cases = [
    for (final raw in fixture['cases']! as List<Object?>)
      raw! as Map<String, Object?>,
  ];

  group('fallbackNoticeOf reference cases', () {
    for (final entry in cases) {
      test('${entry['name']} (${entry['source']})', () {
        final reason = reasons[entry['reason']]!;
        expect(reason.runtimeType.toString(), entry['reason']);
        expect(fallbackNoticeOf(reason).name, entry['expect']);
      });
    }
  });

  test('every refusal type has a case', () {
    expect(cases.map((c) => c['reason']).toSet(), reasons.keys.toSet());
  });

  test('only a newer bundled dataset is expected', () {
    expect(FallbackNotice.values.where((n) => n.isExpected), [
      FallbackNotice.newerBundled,
    ]);
  });
}
