// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/features/backup/domain/container_header.dart';
import 'package:zadrya/features/dataset/domain/strict_json.dart';

/// The `.zadrya` header (ADR 0040, Container layout) and the refusals a
/// reader gives before any key derivation, in order (ADR 0040, Reading order
/// and refusals; ADR 0039, Reading), against container_vectors.json.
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

  Uint8List fileOf(Map<String, Object?> c) =>
      base64.decode(c['fileBase64']! as String);

  test('the layout matches the vectors', () {
    expect(ContainerHeader.length, vectors['headerLength']);
    expect(ContainerHeader.tagLength, vectors['tagLength']);
    expect(ContainerHeader.minimumFileLength, 61);
  });

  group('a valid file', () {
    for (final c in casesOf('valid')) {
      test('decodes and encodes again: ${c['name']}', () {
        final file = fileOf(c);
        final decoded = ContainerHeader.decode(file);
        expect(decoded, isA<HeaderAccepted>());
        final header = (decoded as HeaderAccepted).header;
        expect(header.memoryKiB, c['memoryKiB']);
        expect(header.iterations, c['iterations']);
        expect(header.parallelism, c['parallelism']);
        expect(header.salt, hex(c['salt']));
        expect(header.nonce, hex(c['nonce']));
        expect(header.encode(), file.sublist(0, ContainerHeader.length));
      });
    }
  });

  test('a header for an export carries the export parameters', () {
    final header = ContainerHeader.forExport(
      salt: Uint8List(16),
      nonce: Uint8List(12),
    );
    expect(header.memoryKiB, 65536);
    expect(header.iterations, 3);
    expect(header.parallelism, 1);
    final valid = casesOf('valid').first;
    final rebuilt = ContainerHeader.forExport(
      salt: hex(valid['salt']),
      nonce: hex(valid['nonce']),
    ).encode();
    expect(rebuilt, fileOf(valid).sublist(0, ContainerHeader.length));
  });

  group('the header refusals, in order', () {
    const headerRefusals = {
      'notZadrya': ContainerRefusal.notZadrya,
      'truncated': ContainerRefusal.truncated,
      'newerContainer': ContainerRefusal.newerContainer,
      'unsupportedHeader': ContainerRefusal.unsupportedHeader,
      'parametersOutOfRange': ContainerRefusal.parametersOutOfRange,
    };
    final cases = casesOf('invalid');
    for (final c in cases) {
      final expected = headerRefusals[c['expect']];
      test('${c['name']}: ${expected?.name ?? 'accepted by the header'}', () {
        expect(c['source'], isNotEmpty);
        final decoded = ContainerHeader.decode(fileOf(c));
        if (expected == null) {
          // The tag, the gzip member or the document refuses it later.
          expect(decoded, isA<HeaderAccepted>());
        } else {
          expect(decoded, isA<HeaderRefused>());
          expect((decoded as HeaderRefused).refusal, expected);
        }
      });
    }

    test('every header refusal has a vector', () {
      expect(
        cases.map((c) => c['expect']).toSet(),
        containsAll(headerRefusals.keys),
      );
    });
  });

  group('refusals the vectors do not reach', () {
    Uint8List validFile() => fileOf(casesOf('valid').first);

    test('a magic prefix of one to four bytes is not called foreign', () {
      for (var n = 1; n <= 4; n++) {
        final decoded = ContainerHeader.decode(validFile().sublist(0, n));
        expect((decoded as HeaderRefused).refusal, ContainerRefusal.truncated);
      }
    });

    test('one foreign byte is enough to leave the container', () {
      final decoded = ContainerHeader.decode(Uint8List.fromList([0x7b]));
      expect((decoded as HeaderRefused).refusal, ContainerRefusal.notZadrya);
    });

    test('a foreign magic wins over a short file', () {
      final decoded = ContainerHeader.decode(ascii.encode('ZDRX'));
      expect((decoded as HeaderRefused).refusal, ContainerRefusal.notZadrya);
    });

    test('a newer container wins over an unknown KDF', () {
      final file = validFile()
        ..[4] = 2
        ..[5] = 9;
      final decoded = ContainerHeader.decode(file);
      expect(
        (decoded as HeaderRefused).refusal,
        ContainerRefusal.newerContainer,
      );
    });

    test('an unknown cipher wins over parameters out of range', () {
      final file = validFile()
        ..[6] = 2
        ..[15] = 0;
      final decoded = ContainerHeader.decode(file);
      expect(
        (decoded as HeaderRefused).refusal,
        ContainerRefusal.unsupportedHeader,
      );
    });

    test('the bounds are inclusive and checked one by one', () {
      ContainerRefusal? refusalFor(int m, int t, int p) {
        final file = validFile();
        ByteData.sublistView(file)
          ..setUint32(7, m)
          ..setUint32(11, t)
          ..setUint8(15, p);
        final decoded = ContainerHeader.decode(file);
        return decoded is HeaderRefused ? decoded.refusal : null;
      }

      expect(refusalFor(65536, 3, 1), isNull);
      expect(refusalFor(262144, 10, 4), isNull);
      const out = ContainerRefusal.parametersOutOfRange;
      expect(refusalFor(65535, 3, 1), out);
      expect(refusalFor(262145, 3, 1), out);
      expect(refusalFor(0xffffffff, 3, 1), out);
      expect(refusalFor(65536, 2, 1), out);
      expect(refusalFor(65536, 11, 1), out);
      expect(refusalFor(65536, 0xffffffff, 1), out);
      expect(refusalFor(65536, 3, 0), out);
      expect(refusalFor(65536, 3, 5), out);
    });
  });

  group('encoding refuses what no reader accepts', () {
    test('a salt or nonce of the wrong length', () {
      expect(
        () => ContainerHeader.forExport(
          salt: Uint8List(15),
          nonce: Uint8List(12),
        ),
        throwsArgumentError,
      );
      expect(
        () => ContainerHeader.forExport(
          salt: Uint8List(16),
          nonce: Uint8List(13),
        ),
        throwsArgumentError,
      );
    });

    test('parameters outside the bounds', () {
      expect(
        () => ContainerHeader(
          memoryKiB: 1024,
          iterations: 3,
          parallelism: 1,
          salt: Uint8List(16),
          nonce: Uint8List(12),
        ),
        throwsArgumentError,
      );
    });
  });

  test('the header keeps its own copy of the salt and nonce', () {
    final salt = Uint8List(16);
    final header = ContainerHeader.forExport(salt: salt, nonce: Uint8List(12));
    salt[0] = 1;
    expect(header.salt[0], 0);
    expect(header.encode()[17], 0);
  });
}
