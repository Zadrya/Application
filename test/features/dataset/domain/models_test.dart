// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/features/dataset/domain/json_schema.dart';
import 'package:zadrya/features/dataset/domain/models/release_manifest.dart';
import 'package:zadrya/features/dataset/domain/models/substance_dataset.dart';
import 'package:zadrya/features/dataset/domain/semantic_version.dart';
import 'package:zadrya/features/dataset/domain/strict_json.dart';

/// Every bundled dataset is valid against the vendored schema and reads into
/// the hand-written models and back to the same JSON, so the models cannot
/// drift from the schema unnoticed (docs/adr/0010-dataset-loading.md).
void main() {
  Object? read(String path) => parseStrictJson(File(path).readAsBytesSync());

  final substancesSchema = JsonSchema.fromJson(
    read('assets/dataset/schema/substances.schema.json'),
  );
  final manifestSchema = JsonSchema.fromJson(
    read('assets/dataset/schema/manifest.schema.json'),
  );

  List<String> jsonFilesIn(String directory) =>
      Directory(directory)
          .listSync()
          .whereType<File>()
          .map((f) => f.path)
          .where((p) => p.endsWith('.json'))
          .toList()
        ..sort();

  group('bundled datasets', () {
    final bundled = jsonFilesIn('assets/dataset')
        .where((path) => !path.contains('/schema/'))
        .toList();

    test('there is at least the one the app ships', () {
      expect(bundled, contains('assets/dataset/substances.json'));
    });

    for (final path in bundled) {
      test('$path is valid against the vendored schema', () {
        expect(substancesSchema.validate(read(path)), isEmpty);
      });

      test('$path round-trips through the models', () {
        final json = read(path);
        final dataset = SubstanceDataset.fromJson(json);
        expect(dataset.toJson(), json);
        expect(dataset.substances, isNotEmpty);
      });
    }

    test('the shipped dataset is version 1.0.0 of schema 1.0.0', () {
      final dataset = SubstanceDataset.fromJson(
        read('assets/dataset/substances.json'),
      );
      expect(dataset.datasetVersion, const SemanticVersion(1, 0, 0));
      expect(dataset.schemaVersion, const SemanticVersion(1, 0, 0));
      expect(dataset.attribution.map((a) => a.license), [
        'CC-BY-SA-4.0',
        'CC-BY-4.0',
        'GPL-3.0-or-later',
      ]);
    });
  });

  group('schema fixtures round-trip', () {
    const fixtures = 'test/fixtures/dataset/schema';
    for (final path in jsonFilesIn('$fixtures/substances/valid')) {
      test(path, () {
        final json = read(path);
        expect(substancesSchema.validate(json), isEmpty);
        expect(SubstanceDataset.fromJson(json).toJson(), json);
      });
    }
    for (final path in jsonFilesIn('$fixtures/manifest/valid')) {
      test(path, () {
        final json = read(path);
        expect(manifestSchema.validate(json), isEmpty);
        expect(ReleaseManifest.fromJson(json).toJson(), json);
      });
    }
  });

  group('models', () {
    test('lists are unmodifiable', () {
      final dataset = SubstanceDataset.fromJson(
        read('assets/dataset/substances.json'),
      );
      expect(dataset.substances.clear, throwsUnsupportedError);
      expect(
        () => dataset.substances.first.aliases.add('x'),
        throwsUnsupportedError,
      );
    });

    test('interaction targets read by kind', () {
      expect(
        InteractionTarget.fromJson(const {'kind': 'substance', 'name': 'A'}),
        isA<SubstanceTarget>().having((t) => t.name, 'name', 'A'),
      );
      expect(
        InteractionTarget.fromJson(const {'kind': 'group', 'groupId': 'g'}),
        isA<GroupTarget>().having((t) => t.groupId, 'groupId', 'g'),
      );
      expect(
        InteractionTarget.fromJson(const {'kind': 'other', 'name': 'B'}),
        isA<OtherTarget>().having((t) => t.name, 'name', 'B'),
      );
    });

    test('attributions have value equality', () {
      const a = Attribution(name: 'n', url: 'https://x', license: 'l');
      const b = Attribution(name: 'n', url: 'https://x', license: 'l');
      expect(a, b);
      expect(a.hashCode, b.hashCode);
      expect(
        a == const Attribution(name: 'n', url: 'https://x', license: 'm'),
        isFalse,
      );
    });

    final malformed = <String, Object? Function()>{
      'a dataset that is not an object': () =>
          SubstanceDataset.fromJson(const []),
      'a missing required text': () => Category.fromJson(const {'id': 'a'}),
      'an optional text that is not text': () =>
          Tolerance.fromJson(const {'full': 1}),
      'an optional number that is not a number': () =>
          DurationRange.fromJson(const {'min': 'x'}),
      'a missing array': () =>
          SubstanceGroup.fromJson(const {'id': 'a', 'name': 'b'}),
      'an item that is not text': () => SubstanceGroup.fromJson(const {
        'id': 'a',
        'name': 'b',
        'members': [1],
      }),
      'an unknown interaction kind': () =>
          InteractionTarget.fromJson(const {'kind': 'x', 'name': 'y'}),
      'an unknown route': () => Roa.fromJson(const {'route': 'ocular'}),
      'a version that is not semantic': () =>
          ReleaseManifest.fromJson(const {'datasetVersion': '1'}),
      'an optional object that is not an object': () =>
          Roa.fromJson(const {'route': 'oral', 'dose': 1}),
    };
    for (final MapEntry(key: name, value: parse) in malformed.entries) {
      test('refuses $name', () {
        expect(parse, throwsFormatException);
      });
    }
  });
}
