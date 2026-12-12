// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:cryptography/dart.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/features/dataset/domain/json_schema.dart';
import 'package:zadrya/features/dataset/domain/strict_json.dart';

/// The primitives ADR 0039 chooses (`DartArgon2id`, `DartAesGcm`) against the
/// published vectors and the vectors of tool/backup-vectors.py, and the
/// complete files of container_vectors.json opened by hand with the layout
/// of ADR 0040, so the format is known to interoperate before the app's
/// reader and writer exist.
void main() {
  const fixtures = 'test/fixtures/backup';

  Map<String, Object?> read(String name) =>
      parseStrictJson(File('$fixtures/$name').readAsBytesSync())!
          as Map<String, Object?>;

  List<Map<String, Object?>> casesOf(Map<String, Object?> file, String key) =>
      (file[key]! as List<Object?>).cast<Map<String, Object?>>();

  List<int> hex(Object? text) {
    final s = text! as String;
    return [
      for (var i = 0; i < s.length; i += 2)
        int.parse(s.substring(i, i + 2), radix: 16),
    ];
  }

  String toHex(List<int> bytes) =>
      bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

  group('Argon2id (DartArgon2id)', () {
    for (final c in casesOf(read('argon2id_vectors.json'), 'cases')) {
      test('${c['name']}', () async {
        expect(c['source'], isNotEmpty);
        final kdf = DartArgon2id(
          memory: c['memoryKiB']! as int,
          iterations: c['iterations']! as int,
          parallelism: c['parallelism']! as int,
          hashLength: c['tagLength']! as int,
        );
        final key = await kdf.deriveKey(
          secretKey: SecretKey(hex(c['password'])),
          nonce: hex(c['salt']),
          optionalSecret: hex(c['secret']),
          associatedData: hex(c['associatedData']),
        );
        expect(toHex(await key.extractBytes()), c['tag']);
      });
    }
  });

  group('AES-256-GCM (DartAesGcm)', () {
    for (final c in casesOf(read('aes_gcm_vectors.json'), 'cases')) {
      test('${c['name']}', () async {
        expect(c['source'], isNotEmpty);
        final nonce = hex(c['nonce']);
        final cipher = DartAesGcm.with256bits(nonceLength: nonce.length);
        final key = SecretKey(hex(c['key']));
        final box = await cipher.encrypt(
          hex(c['plaintext']),
          secretKey: key,
          nonce: nonce,
          aad: hex(c['associatedData']),
        );
        expect(toHex(box.cipherText), c['ciphertext']);
        expect(toHex(box.mac.bytes), c['tag']);
        final opened = await cipher.decrypt(
          box,
          secretKey: key,
          aad: hex(c['associatedData']),
        );
        expect(toHex(opened), c['plaintext']);
      });
    }
  });

  group('container vectors', () {
    final vectors = read('container_vectors.json');
    final schema = JsonSchema.fromJson(
      parseStrictJson(
        File('docs/export/zadrya-export-v1.schema.json').readAsBytesSync(),
      ),
    );
    const headerLength = 45;
    const tagLength = 16;

    test('the header is 45 bytes and the tag 16', () {
      expect(vectors['headerLength'], headerLength);
      expect(vectors['tagLength'], tagLength);
    });

    for (final c in casesOf(vectors, 'valid')) {
      test('opens and rebuilds: ${c['name']}', () async {
        expect(c['source'], isNotEmpty);
        final file = base64.decode(c['fileBase64']! as String);
        final password = c['password']! as String;
        expect(toHex(utf8.encode(password)), c['passwordUtf8']);

        // The header, big-endian, as ADR 0040 lays it out.
        final header = Uint8List.sublistView(file, 0, headerLength);
        final view = ByteData.sublistView(header);
        expect(ascii.decode(header.sublist(0, 4)), 'ZDRY');
        expect([header[4], header[5], header[6]], [1, 1, 1]);
        expect(view.getUint32(7), c['memoryKiB']);
        expect(view.getUint32(11), c['iterations']);
        expect(header[15], c['parallelism']);
        expect(header[16], 0);
        expect(toHex(header.sublist(17, 33)), c['salt']);
        expect(toHex(header.sublist(33, 45)), c['nonce']);

        final kdf = DartArgon2id(
          memory: view.getUint32(7),
          iterations: view.getUint32(11),
          parallelism: header[15],
          hashLength: 32,
        );
        final key = await kdf.deriveKey(
          secretKey: SecretKey(utf8.encode(password)),
          nonce: header.sublist(17, 33),
        );
        expect(toHex(await key.extractBytes()), c['key']);

        final cipher = DartAesGcm.with256bits();
        final box = SecretBox(
          file.sublist(headerLength, file.length - tagLength),
          nonce: header.sublist(33, 45),
          mac: Mac(file.sublist(file.length - tagLength)),
        );
        final plaintext = await cipher.decrypt(
          box,
          secretKey: key,
          aad: header,
        );
        expect(base64.encode(plaintext), c['plaintextGzipBase64']);
        final text = utf8.decode(gzip.decode(plaintext));
        expect(text, c['json']);
        expect(schema.validate(parseStrictJsonText(text)), isEmpty);

        // A writer with the same key, nonce and gzip bytes gives the same file.
        final sealed = await cipher.encrypt(
          plaintext,
          secretKey: key,
          nonce: header.sublist(33, 45),
          aad: header,
        );
        expect([...header, ...sealed.cipherText, ...sealed.mac.bytes], file);
      });
    }

    final failing = casesOf(
      vectors,
      'invalid',
    ).where((c) => c['expect'] == 'authenticationFailed').toList();

    test('there are eight files that fail authentication', () {
      expect(failing, hasLength(8));
    });

    for (final c in failing) {
      test('refuses to open: ${c['name']}', () async {
        final file = base64.decode(c['fileBase64']! as String);
        final header = Uint8List.sublistView(file, 0, headerLength);
        final view = ByteData.sublistView(header);
        final kdf = DartArgon2id(
          memory: view.getUint32(7),
          iterations: view.getUint32(11),
          parallelism: header[15],
          hashLength: 32,
        );
        final key = await kdf.deriveKey(
          secretKey: SecretKey(utf8.encode(c['password']! as String)),
          nonce: header.sublist(17, 33),
        );
        final box = SecretBox(
          file.sublist(headerLength, file.length - tagLength),
          nonce: header.sublist(33, 45),
          mac: Mac(file.sublist(file.length - tagLength)),
        );
        await expectLater(
          DartAesGcm.with256bits().decrypt(box, secretKey: key, aad: header),
          throwsA(isA<SecretBoxAuthenticationError>()),
        );
      });
    }

    test('every invalid file names a known refusal and its source', () {
      const refusals = {
        'truncated',
        'notZadrya',
        'newerContainer',
        'unsupportedHeader',
        'parametersOutOfRange',
        'authenticationFailed',
        'corruptPlaintext',
        'invalidJson',
        'newerFormat',
      };
      final invalid = casesOf(vectors, 'invalid');
      expect(invalid, isNotEmpty);
      for (final c in invalid) {
        expect(refusals, contains(c['expect']), reason: '${c['name']}');
        expect(c['source'], isNotEmpty, reason: '${c['name']}');
        base64.decode(c['fileBase64']! as String);
      }
    });
  });
}
