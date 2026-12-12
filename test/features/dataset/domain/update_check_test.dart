// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/features/dataset/domain/dataset_rejection.dart';
import 'package:zadrya/features/dataset/domain/release_verifier.dart';
import 'package:zadrya/features/dataset/domain/semantic_version.dart';
import 'package:zadrya/features/dataset/domain/update_check.dart';

import 'dataset_fallback_test.dart' show reasons;
import 'release_builder.dart';

/// The reference cases (test/fixtures/README.md).
final Map<String, Object?> fixture = jsonDecode(
  File('test/fixtures/dataset/update_check.json').readAsStringSync(),
) as Map<String, Object?>;

List<Map<String, Object?>> _cases(Object? list) => [
  for (final raw in list! as List<Object?>) raw! as Map<String, Object?>,
];

void main() {
  final schemas = vendoredSchemas();

  group('isUpdateAvailable reference cases', () {
    for (final entry in _cases(fixture['available'])) {
      test('${entry['name']} (${entry['source']})', () {
        expect(
          isUpdateAvailable(
            release: SemanticVersion.parse(entry['release']! as String),
            activeVersion: entry['active'] as String?,
            bundledVersion: SemanticVersion.parse(entry['bundled']! as String),
          ),
          entry['expect'],
        );
      });
    }
  });

  group('precheckManifest reference cases', () {
    final manifest = fixture['manifest']! as Map<String, Object?>;
    final base = manifest['base']! as Map<String, Object?>;
    for (final entry in _cases(manifest['cases'])) {
      test('${entry['name']} (${entry['source']})', () {
        final Uint8List bytes;
        if (entry['raw'] case final String raw) {
          bytes = utf8.encode(raw);
        } else {
          final document = {...base};
          (entry['change']! as Map<String, Object?>).forEach((key, value) {
            if (value == '<delete>') {
              document.remove(key);
            } else {
              document[key] = value;
            }
          });
          bytes = encode(document);
        }
        void run() => precheckManifest(
          bytes,
          schemas: schemas,
          releaseVersion: SemanticVersion.parse(entry['release']! as String),
          appVersion: SemanticVersion.parse(entry['app']! as String),
        );
        final expected = entry['expect'];
        if (expected == 'accepted') {
          expect(run, returnsNormally);
        } else {
          expect(
            run,
            throwsA(
              isA<DatasetRejectedException>().having(
                (e) => e.runtimeType.toString(),
                'type',
                expected,
              ),
            ),
          );
        }
      });
    }
  });

  test('an accepted manifest is read into the model', () {
    final manifest = fixture['manifest']! as Map<String, Object?>;
    final read = precheckManifest(
      encode(manifest['base']),
      schemas: schemas,
      releaseVersion: const SemanticVersion(1, 0, 1),
      appVersion: const SemanticVersion(0, 1, 0),
    );
    expect(read.datasetVersion, const SemanticVersion(1, 0, 1));
    expect(read.minAppVersion, const SemanticVersion(0, 1, 0));
  });

  group('outcomeOfRejection reference cases', () {
    final cases = _cases(fixture['outcome']);
    for (final entry in cases) {
      test('${entry['name']} (${entry['source']})', () {
        final reason = reasons[entry['reason']]!;
        expect(reason.runtimeType.toString(), entry['reason']);
        expect(outcomeOfRejection(reason).name, entry['expect']);
      });
    }

    test('every refusal type has a case', () {
      expect(cases.map((c) => c['reason']).toSet(), reasons.keys.toSet());
    });
  });

  test('only a newly installed dataset asks for a confirmation', () {
    expect(UpdateCheckOutcome.values.where((o) => o.isNewDataset), [
      UpdateCheckOutcome.installed,
    ]);
  });
}
