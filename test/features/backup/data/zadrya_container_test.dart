// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/features/backup/data/zadrya_container.dart';
import 'package:zadrya/features/backup/domain/container_header.dart';
import 'package:zadrya/features/backup/domain/export_document_codec.dart';
import 'package:zadrya/features/dataset/domain/json_schema.dart';
import 'package:zadrya/features/dataset/domain/strict_json.dart';

import 'deflate_writer.dart';

/// The `.zadrya` reader and writer against container_vectors.json
/// (docs/adr/0039-export-kdf-and-cipher.md,
/// docs/adr/0040-export-file-layout-and-versioning.md): every valid file
/// opens and seals again byte for byte, every invalid one gives exactly its
/// refusal, and the cases the vectors cannot hold (a plaintext over the cap,
/// each truncation boundary) are built here.
void main() {
  final vectors =
      parseStrictJson(
            File('test/fixtures/backup/container_vectors.json')
                .readAsBytesSync(),
          )!
          as Map<String, Object?>;
  List<Map<String, Object?>> casesOf(String key) =>
      (vectors[key]! as List<Object?>).cast<Map<String, Object?>>();

  Uint8List hex(Object? text) {
    final s = text! as String;
    return Uint8List.fromList([
      for (var i = 0; i < s.length; i += 2)
        int.parse(s.substring(i, i + 2), radix: 16),
    ]);
  }

  Uint8List b64(Object? text) => base64.decode(text! as String);

  // The work runs in this isolate so the coverage sees it; one test below
  // runs the default, Isolate.run.
  Future<R> inline<R>(FutureOr<R> Function() computation) async =>
      await computation();

  ZadryaContainer containerWith([List<int>? randomBytes]) => ZadryaContainer(
    random: randomBytes == null ? null : _FixedBytes(randomBytes),
    run: inline,
  );

  Future<ContainerRefusal?> refusalOf(Future<Object?> Function() action) async {
    try {
      await action();
      return null;
    } on ContainerException catch (error) {
      return error.refusal;
    }
  }

  final exportSchema = JsonSchema.fromJson(
    parseStrictJson(
      File('docs/export/zadrya-export-v1.schema.json').readAsBytesSync(),
    ),
  );
  final first = casesOf('valid').first;
  final firstFile = b64(first['fileBase64']);
  final firstPassword = first['password']! as String;
  final firstJson = utf8.encode(first['json']! as String);

  group('valid files', () {
    for (final c in casesOf('valid')) {
      final file = b64(c['fileBase64']);
      final password = c['password']! as String;
      final json = utf8.encode(c['json']! as String);

      test('opens: ${c['name']}', () async {
        expect(c['source'], isNotEmpty);
        expect(await containerWith().open(file, password), json);
      });

      test('seals again byte for byte: ${c['name']}', () async {
        final header = ContainerHeader(
          memoryKiB: c['memoryKiB']! as int,
          iterations: c['iterations']! as int,
          parallelism: c['parallelism']! as int,
          salt: hex(c['salt']),
          nonce: hex(c['nonce']),
        );
        final sealed = await containerWith().sealPlaintext(
          header,
          b64(c['plaintextGzipBase64']),
          password,
        );
        expect(sealed, file);
      });

      if (c['memoryKiB'] == ContainerHeader.exportMemoryKiB &&
          c['iterations'] == ContainerHeader.exportIterations &&
          c['parallelism'] == ContainerHeader.exportParallelism) {
        test('seal takes its salt and nonce from the generator: '
            '${c['name']}', () async {
          final container = containerWith([
            ...hex(c['salt']),
            ...hex(c['nonce']),
          ]);
          final sealed = await container.seal(json, password);
          // The gzip bytes are not part of the format (ADR 0040), so only
          // the header is the vector's; the rest must open again.
          expect(
            sealed.sublist(0, ContainerHeader.length),
            file.sublist(0, ContainerHeader.length),
          );
          expect(await container.open(sealed, password), json);
        });
      }
    }
  });

  group('invalid files', () {
    // Refusals of the document inside, after the container (ADR 0040,
    // steps 8 and 9): the container opens these, and the export document
    // refuses them.
    const documentRefusals = {'invalidJson', 'newerFormat'};

    for (final c in casesOf('invalid')) {
      final expected = c['expect']! as String;
      test('${c['name']}: $expected', () async {
        expect(c['source'], isNotEmpty);
        final file = b64(c['fileBase64']);
        final password = c['password']! as String;
        if (documentRefusals.contains(expected)) {
          final json = await containerWith().open(file, password);
          expect(
            () => decodeExportDocument(json, schema: exportSchema),
            throwsA(
              isA<ExportDocumentException>().having(
                (e) => e.refusal,
                'refusal',
                ExportRefusal.values.byName(expected),
              ),
            ),
          );
        } else {
          expect(
            await refusalOf(() => containerWith().open(file, password)),
            ContainerRefusal.values.byName(expected),
          );
        }
      });
    }
  });

  group('round trip', () {
    test('a document opens again, and two seals differ', () async {
      final container = containerWith();
      final a = await container.seal(firstJson, 'otra contraseña larga');
      final b = await container.seal(firstJson, 'otra contraseña larga');
      expect(a, isNot(b));
      expect(a.sublist(17, 45), isNot(b.sublist(17, 45)));
      expect(await container.open(a, 'otra contraseña larga'), firstJson);
      expect(await container.open(b, 'otra contraseña larga'), firstJson);
    });

    test('an empty document and a large one', () async {
      final container = containerWith();
      final empty = Uint8List(0);
      expect(
        await container.open(await container.seal(empty, 'pw'), 'pw'),
        empty,
      );
      final large = Uint8List.fromList(
        List.generate(3 << 20, (i) => (i * 7919) >> 5 & 0xff),
      );
      expect(
        await container.open(await container.seal(large, 'pw'), 'pw'),
        large,
      );
    });

    test('runs in another isolate by default', () async {
      final container = ZadryaContainer();
      final sealed = await container.seal(firstJson, firstPassword);
      expect(await container.open(sealed, firstPassword), firstJson);
      expect(
        await refusalOf(() => container.open(sealed, 'not the password')),
        ContainerRefusal.authenticationFailed,
      );
    });

    test('the gzip member names no file, time or system', () {
      final member = compressJson(firstJson);
      expect(member.sublist(0, 4), [0x1f, 0x8b, 8, 0]);
      expect(member.sublist(4, 8), [0, 0, 0, 0]);
      expect(member[9], 255);
      expect(decompressMember(member), firstJson);
    });
  });

  group('refusals', () {
    test('a wrong password', () async {
      expect(
        await refusalOf(
          () => containerWith().open(firstFile, '${firstPassword}x'),
        ),
        ContainerRefusal.authenticationFailed,
      );
    });

    test('a flipped bit in each part of the header', () async {
      final expected = <int, ContainerRefusal>{
        0: ContainerRefusal.notZadrya, // magic
        4: ContainerRefusal.unsupportedHeader, // version 1 becomes 0
        5: ContainerRefusal.unsupportedHeader, // KDF
        6: ContainerRefusal.unsupportedHeader, // cipher
        8: ContainerRefusal.parametersOutOfRange, // m loses its 64 MiB bit
        10: ContainerRefusal.authenticationFailed, // m one KiB more, in range
        14: ContainerRefusal.parametersOutOfRange, // t from 3 to 2
        16: ContainerRefusal.unsupportedHeader, // reserved
        17: ContainerRefusal.authenticationFailed, // salt
        44: ContainerRefusal.authenticationFailed, // nonce
      };
      for (final MapEntry(key: offset, value: refusal) in expected.entries) {
        final file = Uint8List.fromList(firstFile);
        file[offset] ^= 1;
        expect(
          await refusalOf(() => containerWith().open(file, firstPassword)),
          refusal,
          reason: 'byte $offset',
        );
      }
    });

    test('a flipped bit in the ciphertext and in the tag', () async {
      for (final offset in [45, firstFile.length - 17, firstFile.length - 1]) {
        final file = Uint8List.fromList(firstFile);
        file[offset] ^= 0x80;
        expect(
          await refusalOf(() => containerWith().open(file, firstPassword)),
          ContainerRefusal.authenticationFailed,
          reason: 'byte $offset',
        );
      }
    });

    test('truncation at each boundary', () async {
      final expected = <int, ContainerRefusal>{
        0: ContainerRefusal.truncated,
        1: ContainerRefusal.truncated,
        4: ContainerRefusal.truncated, // the magic alone
        5: ContainerRefusal.truncated,
        44: ContainerRefusal.truncated,
        45: ContainerRefusal.truncated, // the header alone
        60: ContainerRefusal.truncated, // one byte short of header and tag
        61: ContainerRefusal.authenticationFailed, // no ciphertext
        firstFile.length - 16: ContainerRefusal.authenticationFailed,
        firstFile.length - 1: ContainerRefusal.authenticationFailed,
      };
      for (final MapEntry(key: length, value: refusal) in expected.entries) {
        expect(
          await refusalOf(
            () => containerWith().open(
              Uint8List.sublistView(firstFile, 0, length),
              firstPassword,
            ),
          ),
          refusal,
          reason: '$length bytes',
        );
      }
    });

    test('the header is refused before any key derivation', () async {
      var ran = false;
      Future<R> watching<R>(FutureOr<R> Function() computation) async {
        ran = true;
        return await computation();
      }

      final file = Uint8List.fromList(firstFile)..[15] = 9; // nine lanes
      final container = ZadryaContainer(run: watching);
      expect(
        await refusalOf(() => container.open(file, firstPassword)),
        ContainerRefusal.parametersOutOfRange,
      );
      expect(ran, isFalse);
    });

    test('a plaintext one byte over the cap is tooLarge', () async {
      final member = zerosMember(maxPlaintextLength + 1);
      expect(member.length, lessThan(2 << 20));
      final header = ContainerHeader.forExport(
        salt: Uint8List(16),
        nonce: Uint8List(12),
      );
      final container = containerWith();
      final file = await container.sealPlaintext(header, member, 'pw');
      expect(
        await refusalOf(() => container.open(file, 'pw')),
        ContainerRefusal.tooLarge,
      );
    });

    test('seal refuses a document its reader would refuse', () async {
      expect(
        await refusalOf(
          () => containerWith().seal(Uint8List(maxPlaintextLength + 1), 'pw'),
        ),
        ContainerRefusal.tooLarge,
      );
    });

    test('a sealed file over the import cap of 50 MB', () async {
      final header = ContainerHeader.forExport(
        salt: Uint8List(16),
        nonce: Uint8List(12),
      );
      // 45 + 16 bytes of header and tag make it one byte over.
      final plaintext = Uint8List(maxContainerFileLength - 60);
      expect(
        await refusalOf(
          () => containerWith().sealPlaintext(header, plaintext, 'pw'),
        ),
        ContainerRefusal.tooLarge,
      );
    });

    test('a wrong gzip header CRC', () {
      final member = compressJson(firstJson);
      final withHeaderCrc = Uint8List.fromList([
        ...member.sublist(0, 3),
        member[3] | 0x02, // FHCRC
        ...member.sublist(4, 10),
        0x12, 0x34, // not the CRC of the header
        ...member.sublist(10),
      ]);
      expect(
        () => decompressMember(withHeaderCrc),
        throwsA(
          isA<ContainerException>().having(
            (e) => e.refusal,
            'refusal',
            ContainerRefusal.corruptPlaintext,
          ),
        ),
      );
    });

    test('a damaged gzip member that dart:io would accept', () {
      final member = compressJson(firstJson);
      ContainerRefusal? refusalFor(List<int> plaintext) {
        try {
          decompressMember(Uint8List.fromList(plaintext));
          return null;
        } on ContainerException catch (error) {
          return error.refusal;
        }
      }

      // dart:io reads these three without complaint.
      expect(gzip.decode([...member, 0]), firstJson);
      expect(refusalFor([...member, 0]), ContainerRefusal.corruptPlaintext);
      expect(
        refusalFor(member.sublist(0, member.length - 3)),
        ContainerRefusal.corruptPlaintext,
      );
      expect(
        refusalFor([...member, ...member]),
        ContainerRefusal.corruptPlaintext,
      );
      // A wrong CRC is left to dart:io, and a wrong length to the scan.
      final crc = Uint8List.fromList(member);
      crc[crc.length - 8] ^= 1;
      expect(refusalFor(crc), ContainerRefusal.corruptPlaintext);
      final size = Uint8List.fromList(member);
      size[size.length - 1] ^= 1;
      expect(refusalFor(size), ContainerRefusal.corruptPlaintext);
    });
  });

  test('the exception names the refusal and nothing else', () async {
    const secret = 'a password nobody may log';
    try {
      await containerWith().open(firstFile, secret);
      fail('opened with the wrong password');
    } on ContainerException catch (error) {
      expect(error.toString(), 'ContainerException(authenticationFailed)');
      expect(error.toString(), isNot(contains(secret)));
    }
  });
}

/// A generator that returns fixed bytes, so a seal reproduces a vector.
final class _FixedBytes implements Random {
  new(this._bytes);

  final List<int> _bytes;
  int _next = 0;

  @override
  int nextInt(int max) {
    expect(max, 256);
    return _bytes[_next++];
  }

  @override
  bool nextBool() => throw UnimplementedError();

  @override
  double nextDouble() => throw UnimplementedError();
}
