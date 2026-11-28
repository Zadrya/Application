// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/features/dataset/domain/dataset_rejection.dart';
import 'package:zadrya/features/dataset/domain/pinned_keys.dart';
import 'package:zadrya/features/dataset/domain/release_verifier.dart';
import 'package:zadrya/features/dataset/domain/semantic_version.dart';
import 'package:zadrya/features/dataset/domain/signature.dart';
import 'package:zadrya/features/dataset/domain/strict_json.dart';

import 'release_builder.dart';
import 'signing_helpers.dart';

/// Reference cases: `verify_release` in Zadrya/Data and the rules of its
/// ADR 3 for the app, one refusal per check, in the order of the checks.
void main() {
  final schemas = vendoredSchemas();
  const app = SemanticVersion(0, 1, 0);
  const bundled = SemanticVersion(1, 0, 0);
  late TestSigner signer;
  late TestSigner other;

  setUpAll(() async {
    signer = await TestSigner.generate('current');
    other = await TestSigner.generate('other');
  });

  Future<VerifiedRelease> verify(
    ReleaseFiles files, {
    List<PinnedKey>? keys,
    SemanticVersion? active,
    SemanticVersion appVersion = app,
  }) => verifyRelease(
    files: files,
    pinnedKeys: keys ?? [signer.pinned],
    schemas: schemas,
    appVersion: appVersion,
    bundledVersion: bundled,
    activeVersion: active,
  );

  Matcher rejectedWith<T extends DatasetRejectedException>() =>
      throwsA(isA<T>());

  ReleaseFiles withSignature(ReleaseFiles files, List<int> signature) =>
      ReleaseFiles(
        substances: files.substances,
        signature: Uint8List.fromList(signature),
        manifest: files.manifest,
      );

  ReleaseFiles withManifest(ReleaseFiles files, List<int> manifest) =>
      ReleaseFiles(
        substances: files.substances,
        signature: files.signature,
        manifest: Uint8List.fromList(manifest),
      );

  Uint8List minimal({String version = '1.0.1', String schema = '1.0.0'}) =>
      encode(minimalDataset(datasetVersion: version, schemaVersion: schema));

  group('accepts', () {
    test('the real dataset, signed and with its manifest', () async {
      final bytes = File('assets/dataset/substances.json').readAsBytesSync();
      final release = await verify(await signedRelease(signer, bytes));
      expect(release.key, signer.pinned);
      expect(release.loaded.dataset.datasetVersion, bundled);
      expect(release.loaded.sha256, sha256Hex(bytes));
      expect(release.unsignedMinAppVersion, app);
    });

    test('a release signed by the second pinned key', () async {
      final release = await verify(
        await signedRelease(other, minimal()),
        keys: [signer.pinned, other.pinned],
      );
      expect(release.key.name, 'other');
    });

    test('the same version as the active one, and an older patch of the '
        'schema', () async {
      final release = await verify(
        await signedRelease(signer, minimal()),
        active: const SemanticVersion(1, 0, 1),
      );
      expect(release.loaded.dataset.datasetVersion.toString(), '1.0.1');
    });
  });

  group('step 1, signature: refuses', () {
    test('an invalid signature', () async {
      final files = await signedRelease(signer, minimal());
      final signature = await other.signatureFile(utf8.encode('other bytes'));
      expect(
        verify(withSignature(files, signature)),
        rejectedWith<SignatureMismatchException>(),
      );
    });

    test('a release signed by a key that is not pinned', () async {
      expect(
        verify(await signedRelease(other, minimal())),
        rejectedWith<SignatureMismatchException>(),
      );
    });

    test('a truncated signature', () async {
      final files = await signedRelease(signer, minimal());
      final truncated = [...files.signature.sublist(0, 84), 0x0A];
      expect(
        verify(withSignature(files, truncated)),
        rejectedWith<SignatureFormatException>(),
      );
    });

    test('tampered bytes, even with a manifest that matches them', () async {
      final files = await signedRelease(signer, minimal());
      final tampered = minimal(version: '9.0.0');
      expect(
        verify(
          ReleaseFiles(
            substances: tampered,
            signature: files.signature,
            manifest: encode(manifestFor(tampered)),
          ),
        ),
        rejectedWith<SignatureMismatchException>(),
      );
    });

    test('a release not signed by a production key', () async {
      expect(productionPinnedKeys, isNotEmpty);
      expect(
        verify(
          await signedRelease(signer, minimal()),
          keys: productionPinnedKeys,
        ),
        rejectedWith<SignatureMismatchException>(),
      );
    });

    test('every release when no key is pinned', () async {
      expect(
        verify(await signedRelease(signer, minimal()), keys: const []),
        rejectedWith<NoPinnedKeysException>(),
      );
    });

    test('before reading the manifest or the dataset', () async {
      final files = ReleaseFiles(
        substances: utf8.encode('not json'),
        signature: utf8.encode('not a signature'),
        manifest: utf8.encode('not json'),
      );
      expect(verify(files), rejectedWith<SignatureFormatException>());
    });
  });

  group('step 2, hash: refuses', () {
    test('a wrong hash', () async {
      final files = await signedRelease(
        signer,
        minimal(),
        manifestOverrides: {'sha256': '0' * 64},
      );
      expect(verify(files), rejectedWith<HashMismatchException>());
    });

    test('a manifest without a hash', () async {
      final files = await signedRelease(signer, minimal());
      final manifest = parseStrictJson(files.manifest)! as Map<String, Object?>;
      expect(
        verify(withManifest(files, encode({...manifest}..remove('sha256')))),
        rejectedWith<HashMismatchException>(),
      );
    });

    test('a manifest that is not strict JSON', () async {
      final files = await signedRelease(signer, minimal());
      expect(
        verify(withManifest(files, utf8.encode('{"sha256": 1, "sha256": 2}'))),
        rejectedWith<ManifestFormatException>(),
      );
      expect(
        verify(withManifest(files, utf8.encode('[]'))),
        rejectedWith<ManifestFormatException>(),
      );
    });
  });

  group('step 3, schemas: refuses', () {
    test('a future schema major', () async {
      final bytes = minimal(schema: '2.0.0');
      expect(
        verify(await signedRelease(signer, bytes)),
        rejectedWith<SchemaMajorUnsupportedException>(),
      );
    });

    test('a future schema minor', () async {
      final bytes = minimal(schema: '1.1.0');
      expect(
        verify(await signedRelease(signer, bytes)),
        rejectedWith<SchemaMinorTooNewException>(),
      );
    });

    test('a manifest that breaks its schema', () async {
      final files = await signedRelease(
        signer,
        minimal(),
        manifestOverrides: {'date': '2026-02-30'},
      );
      expect(
        verify(files),
        throwsA(
          isA<SchemaViolationException>()
              .having((e) => e.document, 'document', 'manifest.json')
              .having((e) => e.violations.single.keyword, 'keyword', 'format'),
        ),
      );
    });

    test('a signed dataset that breaks its schema', () async {
      final bytes = encode({...minimalDataset(), 'extra': true});
      expect(
        verify(await signedRelease(signer, bytes)),
        throwsA(
          isA<SchemaViolationException>().having(
            (e) => e.document,
            'document',
            'substances.json',
          ),
        ),
      );
    });

    test('a signed dataset that is not strict JSON', () async {
      final bytes = utf8.encode('{"a": NaN}');
      expect(
        verify(
          await signedRelease(
            signer,
            bytes,
            manifestOverrides: {
              'datasetVersion': '1.0.0',
              'schemaVersion': '1.0.0',
              'attribution': minimalDataset()['attribution'],
            },
          ),
        ),
        rejectedWith<DatasetFormatException>(),
      );
    });

    test(
      'a signed schema version that is not a version, by the schema',
      () async {
        final bytes = minimal(schema: 'one');
        expect(
          verify(
            await signedRelease(
              signer,
              bytes,
              manifestOverrides: {'schemaVersion': '1.0.0'},
            ),
          ),
          rejectedWith<SchemaViolationException>(),
        );
      },
    );
  });

  group('versions the schema allows but the app cannot read: refuses', () {
    // The schema's pattern takes any number of digits; the app reads
    // components up to 2^53 - 1 only, and refuses the rest with a type.
    const oversized = '0.1.99999999999999999';

    test('an oversized minAppVersion in the manifest', () async {
      expect(
        verify(
          await signedRelease(signer, minimal(), minAppVersion: oversized),
        ),
        rejectedWith<ManifestFormatException>(),
      );
    });

    test('an oversized datasetVersion in the manifest', () async {
      expect(
        verify(
          await signedRelease(
            signer,
            minimal(),
            manifestOverrides: {'datasetVersion': oversized},
          ),
        ),
        rejectedWith<ManifestFormatException>(),
      );
    });

    test('an oversized datasetVersion in the signed dataset', () async {
      expect(
        verify(
          await signedRelease(
            signer,
            minimal(version: oversized),
            manifestOverrides: {'datasetVersion': '1.0.1'},
          ),
        ),
        rejectedWith<DatasetFormatException>(),
      );
    });

    test('an oversized datasetVersion in the bundled dataset', () {
      expect(
        () => loadBundledDataset(minimal(version: oversized), schemas),
        throwsA(isA<DatasetFormatException>()),
      );
    });
  });

  group('step 4, consistency: refuses a manifest that states another', () {
    final cases = {
      'schemaVersion': {'schemaVersion': '1.0.1'},
      'datasetVersion': {'datasetVersion': '1.0.2'},
      'attribution': {
        'attribution': [
          {'name': 'Someone else', 'url': 'https://x.org', 'license': 'MIT'},
        ],
      },
      'attribution count': {
        'attribution': [
          ...minimalDataset()['attribution']! as List<Object?>,
          ...minimalDataset()['attribution']! as List<Object?>,
        ],
      },
    };
    for (final MapEntry(key: name, value: overrides) in cases.entries) {
      test(name, () async {
        final files = await signedRelease(
          signer,
          minimal(),
          manifestOverrides: overrides,
        );
        expect(verify(files), rejectedWith<ManifestMismatchException>());
      });
    }
  });

  group('step 5, versions: refuses', () {
    test('a dataset older than the active one', () async {
      expect(
        verify(
          await signedRelease(signer, minimal()),
          active: const SemanticVersion(1, 0, 2),
        ),
        rejectedWith<DatasetDowngradeException>(),
      );
    });

    test('a dataset older than the bundled one', () async {
      expect(
        verify(await signedRelease(signer, minimal(version: '0.9.9'))),
        rejectedWith<DatasetDowngradeException>(),
      );
    });

    test('by number, not by text', () async {
      expect(
        verify(
          await signedRelease(signer, minimal(version: '1.9.0')),
          active: const SemanticVersion(1, 10, 0),
        ),
        rejectedWith<DatasetDowngradeException>(),
      );
    });
  });

  group('step 6, app version: refuses', () {
    test('a too new minimum app version', () async {
      expect(
        verify(await signedRelease(signer, minimal(), minAppVersion: '0.2.0')),
        rejectedWith<AppTooOldException>(),
      );
    });

    test('and accepts an equal or lower one', () async {
      final release = await verify(
        await signedRelease(signer, minimal(), minAppVersion: '0.0.9'),
      );
      expect(release.unsignedMinAppVersion.toString(), '0.0.9');
    });
  });

  group('the bundled dataset', () {
    test('loads with its hash and no key', () {
      final bytes = File('assets/dataset/substances.json').readAsBytesSync();
      final loaded = loadBundledDataset(bytes, schemas);
      expect(loaded.sha256, sha256Hex(bytes));
      expect(loaded.verifiedBy, isNull);
      expect(loaded.dataset.substances, isNotEmpty);
    });

    test('is refused when corrupt, of a future schema or invalid', () {
      expect(
        () => loadBundledDataset(utf8.encode('{'), schemas),
        throwsA(isA<DatasetFormatException>()),
      );
      expect(
        () => loadBundledDataset(minimal(schema: '2.0.0'), schemas),
        throwsA(isA<SchemaMajorUnsupportedException>()),
      );
      expect(
        () => loadBundledDataset(encode({'schemaVersion': '1.0.0'}), schemas),
        throwsA(isA<SchemaViolationException>()),
      );
    });
  });

  test('the supported schema version is the vendored one', () {
    final schema =
        parseStrictJson(
              File('assets/dataset/schema/substances.schema.json')
                  .readAsBytesSync(),
            )!
            as Map<String, Object?>;
    expect(
      schema[r'$comment'],
      startsWith('Schema version $supportedSchemaVersion.'),
    );
  });

  test('a schema violation lists at most five violations', () {
    final error = loadErrorFor(schemas);
    expect(error.violations.length, greaterThan(5));
    expect(error.message, contains('more'));
  });
}

SchemaViolationException loadErrorFor(DatasetSchemas schemas) {
  try {
    loadBundledDataset(encode({'schemaVersion': '1.0.0'}), schemas);
  } on SchemaViolationException catch (error) {
    return error;
  }
  throw StateError('not refused');
}
