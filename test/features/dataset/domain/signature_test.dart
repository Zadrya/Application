// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:cryptography/dart.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/features/dataset/domain/dataset_rejection.dart';
import 'package:zadrya/features/dataset/domain/signature.dart';

import 'signing_helpers.dart';

/// Reference cases: the public vectors of Zadrya/Data tests/test_signing.py
/// (test/fixtures/dataset/README.md). Other keys are made here, in memory.
void main() {
  Uint8List hex(String text) => Uint8List.fromList([
    for (var i = 0; i < text.length; i += 2)
      int.parse(text.substring(i, i + 2), radix: 16),
  ]);

  // RFC 8032, section 7.1: (public key, message, signature).
  final rfc8032 = {
    'test-1': (
      'd75a980182b10ab7d54bfed3c964073a0ee172f3daa62325af021a68f707511a',
      '',
      'e5564300c360ac729086e2cc806e828a84877f1eb8e5d974d873e06522490155'
          '5fb8821590a33bacc61e39701cf9b46bd25bf5f0595bbe24655141438e7a100b',
    ),
    'test-2': (
      '3d4017c3e843895a92b70aa74d1b7ebc9c982ccf2ec4968cc0cd55f12af4660c',
      '72',
      '92a009a9f0d4cab8720e820b5f642540a2b27b5416503f8fb3762223ebdb69da'
          '085ac1e43e15996e458f3613d0f11d8c387b2eaeb4302aeeb00d291612bb0c00',
    ),
    'test-3': (
      'fc51cd8e6218a1a38da47ed00230f0580816ed13ba3303ac5deb911548908025',
      'af82',
      '6291d657deec24024827e69c3abe01a30ce548a284743a445e3680d7db5ac3ac'
          '18ff9b538d16f290ae67f760984dc6594a7c15e9716ed28dc027beceea1ec40a',
    ),
    'test-sha-abc': (
      'ec172b93ad5e563bf4932c70e1245034c35467ef2efd4d64ebf819683467e2bf',
      'ddaf35a193617abacc417349ae20413112e6fa4e89a97ea20a9eeee64b55d39a'
          '2192992a274fc1a836ba3c23a3feebbd454d4423643ce80e2a9ac94fa54ca49f',
      'dc2a4459e7369633a52b1bf277839a00201009a3efbf3ecb69bea2186c26b589'
          '09351fc9ac90b3ecfdfbc7c66431e0303dca179c138ac17ad9bef1177331a704',
    ),
  };

  // Test 1 with the group order added to S: refused (RFC 8032, 5.1.7).
  final nonCanonicalS = hex(
    'e5564300c360ac729086e2cc806e828a84877f1eb8e5d974d873e06522490155'
    '4c8c7872aa064e049dbb3013fbf29380d25bf5f0595bbe24655141438e7a101b',
  );

  // The fixed signature file vector of Zadrya/Data.
  const vectorKey = 'VsSDXcblStZYUVXAXtuLVLgyOUWHrAHPhIuLQtUlEz8=';
  final vectorMessage = utf8.encode(
    '{"zadrya": "signature format test vector"}\n',
  );
  final vectorFile = ascii.encode(
    '9OCpXV8BXM20aFaB7Rf0iopgidcGnOx7p2+ZM+ypABn+FL5ezWkVeGer9pO/FHLC/'
    'LxW20M8y8NjgC6/6Z6PCA==\n',
  );

  group('Ed25519 verification', () {
    for (final MapEntry(key: name, value: (key, message, sig))
        in rfc8032.entries) {
      test('accepts RFC 8032 $name', () async {
        final pinned = PinnedKey(name, hex(key));
        expect(await verifySignature(hex(message), hex(sig), [pinned]), pinned);
      });
    }

    test('refuses a signature with a non-canonical S', () async {
      final (key, message, _) = rfc8032['test-1']!;
      expect(
        verifySignature(hex(message), nonCanonicalS, [
          PinnedKey('k', hex(key)),
        ]),
        throwsA(isA<SignatureMismatchException>()),
      );
    });

    test('accepts the signature file vector', () async {
      final pinned = PinnedKey.fromBase64('vector', vectorKey);
      final signature = decodeSignatureFile(vectorFile);
      expect(
        (await verifySignature(vectorMessage, signature, [pinned])).name,
        'vector',
      );
      expect('${base64.encode(signature)}\n', ascii.decode(vectorFile));
      expect(pinned.base64Text, vectorKey);
    });

    test('says which of two pinned keys signed', () async {
      final current = await TestSigner.generate('current');
      final next = await TestSigner.generate('next');
      final data = utf8.encode('{"substances": []}\n');
      for (final signer in [current, next]) {
        final signature = await signer.sign(data);
        final keys = [current.pinned, next.pinned];
        expect(
          (await verifySignature(data, signature, keys)).name,
          signer.name,
        );
      }
    });

    test('refuses a key that is not pinned', () async {
      final signer = await TestSigner.generate('signer');
      final other = await TestSigner.generate('other');
      final data = utf8.encode('data');
      expect(
        verifySignature(data, await signer.sign(data), [other.pinned]),
        throwsA(isA<SignatureMismatchException>()),
      );
    });

    test('refuses every single bit flip of the data', () async {
      final signer = await TestSigner.generate('k');
      final data = utf8.encode('{"a": 1}\n');
      final signature = await signer.sign(data);
      for (var i = 0; i < data.length * 8; i++) {
        final flipped = Uint8List.fromList(data);
        flipped[i ~/ 8] ^= 1 << (i % 8);
        await expectLater(
          verifySignature(flipped, signature, [signer.pinned]),
          throwsA(isA<SignatureMismatchException>()),
        );
      }
    });

    test('refuses appended and removed bytes', () async {
      final signer = await TestSigner.generate('k');
      final data = utf8.encode('{"a": 1}\n');
      final signature = await signer.sign(data);
      for (final changed in [
        [...data, 0x0A],
        data.sublist(0, data.length - 1),
      ]) {
        await expectLater(
          verifySignature(changed, signature, [signer.pinned]),
          throwsA(isA<SignatureMismatchException>()),
        );
      }
    });

    test('refuses a tampered signature', () async {
      final signer = await TestSigner.generate('k');
      final data = utf8.encode('data');
      final signature = await signer.sign(data);
      signature[10] ^= 0x01;
      expect(
        verifySignature(data, signature, [signer.pinned]),
        throwsA(isA<SignatureMismatchException>()),
      );
    });

    for (final length in [0, 63, 65]) {
      test('refuses a signature of $length bytes before verifying', () async {
        final signer = await TestSigner.generate('k');
        expect(
          verifySignature([1], Uint8List(length), [signer.pinned]),
          throwsA(isA<SignatureFormatException>()),
        );
      });
    }

    test('refuses everything when no key is pinned', () async {
      final signer = await TestSigner.generate('k');
      final data = utf8.encode('data');
      expect(
        verifySignature(data, await signer.sign(data), const []),
        throwsA(isA<NoPinnedKeysException>()),
      );
    });

    test('refuses the same key pinned twice, under any names', () async {
      final signer = await TestSigner.generate('k');
      final data = utf8.encode('data');
      expect(
        verifySignature(data, await signer.sign(data), [
          signer.pinned,
          PinnedKey('k-again', signer.pinned.raw),
        ]),
        throwsA(isA<PinnedKeyRejectedException>()),
      );
    });

    test('refuses more keys than a rotation needs', () async {
      final signers = [
        for (final name in ['a', 'b', 'c']) await TestSigner.generate(name),
      ];
      final data = utf8.encode('data');
      expect(
        verifySignature(data, await signers.first.sign(data), [
          for (final s in signers) s.pinned,
        ]),
        throwsA(isA<TooManyPinnedKeysException>()),
      );
    });
  });

  group('signature file', () {
    final good = base64.encode(List.generate(64, (i) => i));

    test('decodes the one spelling', () {
      expect(
        decodeSignatureFile(ascii.encode('$good\n')),
        List.generate(64, (i) => i),
      );
    });

    final refused = <String, List<int>>{
      'empty': [],
      'only a line feed': [0x0A],
      'no line feed': ascii.encode(good),
      'two line feeds': ascii.encode('$good\n\n'),
      'a carriage return': ascii.encode('$good\r\n'),
      'a leading space': ascii.encode(' $good\n'),
      'a trailing space': ascii.encode('$good \n'),
      'truncated': ascii.encode('${good.substring(0, 84)}\n'),
      'a line feed inside': ascii.encode(
        '${good.substring(0, 44)}\n${good.substring(44)}',
      ),
      'a line feed instead of data': ascii.encode(
        '${good.substring(0, 40)}\n${good.substring(40, 87)}\n',
      ),
      'a space instead of the line feed': ascii.encode(
        '${good.substring(0, 87)} ',
      ),
      'not base64': ascii.encode('!${good.substring(1)}\n'),
      'too long': ascii.encode('${good}A\n'),
      'the URL-safe alphabet': ascii.encode(
        '${base64Url.encode(List.filled(64, 0xff))}\n',
      ),
      'no padding': ascii.encode('${good.substring(0, 86)}\n'),
      'misplaced padding': ascii.encode('${good.substring(0, 85)}===\n'),
      '65 bytes in 88 characters': ascii.encode(
        '${base64.encode(List.filled(65, 0)).substring(0, 88)}\n',
      ),
      'unused bits set': ascii.encode('${good.substring(0, 85)}/==\n'),
      'raw signature bytes': List.filled(64, 0),
      'hexadecimal': ascii.encode(
        List.generate(64, (i) => i.toRadixString(16).padLeft(2, '0')).join(),
      ),
      'padding in the middle': ascii.encode(
        '${good.substring(0, 40)}==${good.substring(42)}\n',
      ),
    };
    for (final MapEntry(key: name, value: bytes) in refused.entries) {
      test('refuses $name', () {
        expect(
          () => decodeSignatureFile(bytes),
          throwsA(isA<SignatureFormatException>()),
        );
      });
    }
  });

  group('points of small order', () {
    // The seven y values, two of them non-canonical, each with both signs.
    final smallOrderY = [
      '0000000000000000000000000000000000000000000000000000000000000000',
      '0100000000000000000000000000000000000000000000000000000000000000',
      'ecffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff7f',
      'edffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff7f',
      'eeffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff7f',
      '26e8958fc2b227b045c3f489f2ef98f0d5dfac05d3c63339b13802886d53fc05',
      'c7176a703d4dd84fba3c0b760d10670f2a2053fa2c39ccc64ec7fd7792ac037a',
    ];
    final encodings = [
      for (final y in smallOrderY)
        for (final sign in [0, 0x80]) hex(y)..[31] |= sign,
    ];

    test('are fourteen encodings', () {
      expect(encodings.map(base64.encode).toSet(), hasLength(14));
    });

    for (final raw in encodings) {
      test('refuses ${base64.encode(raw)} wherever a key enters', () {
        expect(isSmallOrder(raw), isTrue);
        expect(
          () => PinnedKey('weak', raw),
          throwsA(isA<PinnedKeyRejectedException>()),
        );
        expect(
          () => PinnedKey.fromBase64('weak', base64.encode(raw)),
          throwsA(isA<PinnedKeyRejectedException>()),
        );
      });
    }

    test('the forgery works against the library without the check', () async {
      // R is the neutral point and S is zero: with the neutral point as the
      // public key, this signature verifies for every message.
      final neutral = hex(smallOrderY[1]);
      final forged = Uint8List(64)..[0] = 1;
      final verified = await DartEd25519().verify(
        utf8.encode('any message'),
        signature: Signature(
          forged,
          publicKey: SimplePublicKey(neutral, type: KeyPairType.ed25519),
        ),
      );
      expect(verified, isTrue);
    });

    test('real keys are not points of small order', () {
      expect(isSmallOrder(hex(rfc8032['test-1']!.$1)), isFalse);
      expect(isSmallOrder(base64.decode(vectorKey)), isFalse);
      expect(isSmallOrder(Uint8List(31)), isFalse);
    });
  });

  group('pinned keys', () {
    for (final length in [0, 31, 33]) {
      test('refuses a key of $length bytes', () {
        expect(
          () => PinnedKey('k', Uint8List(length)),
          throwsA(isA<PinnedKeyRejectedException>()),
        );
      });
    }

    test('refuses base64 that is not canonical or not base64', () {
      expect(
        () => PinnedKey.fromBase64('k', '${vectorKey.substring(0, 42)}9='),
        throwsA(isA<PinnedKeyRejectedException>()),
      );
      expect(
        () => PinnedKey.fromBase64('k', '%%%%'),
        throwsA(isA<PinnedKeyRejectedException>()),
      );
    });

    test('have value equality', () {
      final a = PinnedKey.fromBase64('vector', vectorKey);
      expect(a, PinnedKey('vector', base64.decode(vectorKey)));
      expect(
        a.hashCode,
        PinnedKey('vector', base64.decode(vectorKey)).hashCode,
      );
      expect(a == PinnedKey('other', base64.decode(vectorKey)), isFalse);
    });

    test('a refusal names what was refused', () {
      expect(
        const NoPinnedKeysException('x').toString(),
        'DatasetRejectedException: x',
      );
    });
  });
}
