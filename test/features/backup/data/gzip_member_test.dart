// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/features/backup/data/gzip_member.dart';
import 'package:zadrya/features/backup/domain/container_header.dart';

import 'deflate_writer.dart';

/// The scan of the one gzip member (RFC 1952, RFC 1951) a `.zadrya`
/// plaintext must be (docs/adr/0040-export-file-layout-and-versioning.md,
/// Plaintext): where the member ends, how much it writes and the cap.
void main() {
  ContainerRefusal? refusalOf(List<int> member, {int? cap}) {
    try {
      final bytes = Uint8List.fromList(member);
      if (cap == null) {
        scanGzipMember(bytes);
      } else {
        scanGzipMember(bytes, cap: cap);
      }
      return null;
    } on GzipMemberException catch (error) {
      return error.refusal;
    }
  }

  const corrupt = ContainerRefusal.corruptPlaintext;

  /// A member around the deflate bits written by [build], padded with
  /// [padding] bytes of ones so a decoder that reads on finds bits, and a
  /// trailer of zeros.
  List<int> member(void Function(BitWriter bits) build, {int padding = 4}) {
    final bits = BitWriter();
    build(bits);
    return [
      ...gzipHeader,
      ...bits.done(),
      for (var i = 0; i < padding; i++) 0xff,
      ...List.filled(8, 0),
    ];
  }

  /// A dynamic block header: 257 literal codes, 1 distance code, and the
  /// first four code length codes (for 16, 17, 18 and 0) of [lengths].
  void dynamicHeader(BitWriter bits, List<int> lengths) {
    bits
      ..write(1, 1)
      ..write(2, 2)
      ..write(0, 5)
      ..write(0, 5)
      ..write(0, 4);
    for (final length in lengths) {
      bits.write(length, 3);
    }
  }

  group('counts what a member writes', () {
    final text = utf8.encode('{"formatVersion": 1, "experiences": []}\n' * 50);

    test('fixed and dynamic Huffman blocks', () {
      expect(scanGzipMember(Uint8List.fromList(gzip.encode([0x61]))), 1);
      expect(scanGzipMember(Uint8List.fromList(gzip.encode(text))), 2000);
    });

    test('stored blocks, several of them', () {
      final data = List.generate(150000, (i) => i * 31 & 0xff);
      final stored = GZipCodec(level: 0).encode(data);
      expect(scanGzipMember(Uint8List.fromList(stored)), data.length);
    });

    test('an empty document', () {
      expect(scanGzipMember(Uint8List.fromList(gzip.encode([]))), 0);
    });

    test('a header with extra field, name, comment and header CRC', () {
      final body = gzip.encode(text).sublist(10);
      final withFields = [
        0x1f, 0x8b, 8, 0x1e, 0, 0, 0, 0, 0, 255, //
        3, 0, 1, 2, 3, // FEXTRA
        ...ascii.encode('export.json'), 0, // FNAME
        ...ascii.encode('a comment'), 0, // FCOMMENT
        0xaa, 0xbb, // FHCRC, left to dart:io
        ...body,
      ];
      expect(scanGzipMember(Uint8List.fromList(withFields)), text.length);
    });
  });

  group('the cap', () {
    test('exactly 2^28 bytes is accepted, one more is tooLarge', () {
      expect(
        scanGzipMember(zerosMember(maxPlaintextLength)),
        maxPlaintextLength,
      );
      expect(
        refusalOf(zerosMember(maxPlaintextLength + 1)),
        ContainerRefusal.tooLarge,
      );
    });

    test('a smaller cap, for literals, copies and stored blocks', () {
      final text = gzip.encode(List.filled(10, 0x61));
      expect(refusalOf(text, cap: 10), isNull);
      expect(refusalOf(text, cap: 9), ContainerRefusal.tooLarge);
      expect(refusalOf(zerosMember(1000), cap: 999), ContainerRefusal.tooLarge);
      final stored = GZipCodec(level: 0).encode(List.filled(100, 1));
      expect(refusalOf(stored, cap: 99), ContainerRefusal.tooLarge);
    });

    test('the cap stops the scan before damage further on', () {
      final cut = zerosMember(100000).sublist(0, 300);
      expect(refusalOf(cut), corrupt);
      expect(refusalOf(cut, cap: 1000), ContainerRefusal.tooLarge);
    });
  });

  group('where the member ends', () {
    final valid = gzip.encode(utf8.encode('{"formatVersion": 1}'));

    test('any byte after it, a second member, any truncation', () {
      expect(refusalOf(valid), isNull);
      expect(refusalOf([...valid, 0]), corrupt);
      expect(refusalOf([...valid, ...valid]), corrupt);
      for (var length = 0; length < valid.length; length++) {
        expect(refusalOf(valid.sublist(0, length)), corrupt, reason: '$length');
      }
    });

    test('a trailer length that is not the output length', () {
      final size = [...valid];
      size[size.length - 4] ^= 1;
      expect(refusalOf(size), corrupt);
    });
  });

  group('a damaged header', () {
    final valid = gzip.encode([1, 2, 3]);

    test('magic, method and reserved flags', () {
      expect(refusalOf([0x1f, 0x8c, ...valid.sublist(2)]), corrupt);
      expect(refusalOf([0x1f, 0x8b, 7, ...valid.sublist(3)]), corrupt);
      expect(refusalOf([0x1f, 0x8b, 8, 0x20, ...valid.sublist(4)]), corrupt);
    });

    test('fields that run past the end', () {
      expect(
        refusalOf([...gzipHeader.take(3), 0x08, 0, 0, 0, 0, 0, 255, 0x41]),
        corrupt,
      );
      expect(
        refusalOf([...gzipHeader.take(3), 0x04, 0, 0, 0, 0, 0, 255, 9, 0]),
        corrupt,
      );
    });
  });

  group('a damaged deflate stream', () {
    test('block type 3', () {
      expect(
        refusalOf(
          member(
            (b) => b
              ..write(1, 1)
              ..write(3, 2),
          ),
        ),
        corrupt,
      );
    });

    test('a stored block whose length does not match its complement', () {
      expect(
        refusalOf([...gzipHeader, 0x01, 5, 0, 5, 0, 1, 2, 3, 4, 5]),
        corrupt,
      );
    });

    test('a copy before any byte was written', () {
      final m = member(
        (b) => b
          ..write(1, 1)
          ..write(1, 2)
          ..code(1, 7) // length 3
          ..code(0, 5), // distance 1
      );
      expect(refusalOf(m), corrupt);
    });

    test('length and distance symbols the format does not define', () {
      final length286 = member(
        (b) => b
          ..write(1, 1)
          ..write(1, 2)
          ..code(0x30, 8)
          ..code(0xc6, 8),
      );
      expect(refusalOf(length286), corrupt);
      final distance30 = member(
        (b) => b
          ..write(1, 1)
          ..write(1, 2)
          ..code(0x30, 8)
          ..code(1, 7)
          ..code(30, 5),
      );
      expect(refusalOf(distance30), corrupt);
    });

    test('too many literal codes', () {
      final m = member(
        (b) => b
          ..write(1, 1)
          ..write(2, 2)
          ..write(30, 5)
          ..write(0, 5)
          ..write(0, 4),
      );
      expect(refusalOf(m), corrupt);
    });

    test('an over-subscribed code', () {
      expect(refusalOf(member((b) => dynamicHeader(b, [1, 1, 1, 1]))), corrupt);
    });

    test('a code the table does not assign', () {
      // Only symbol 0 has a code ("0"), and the stream continues with ones.
      expect(refusalOf(member((b) => dynamicHeader(b, [0, 0, 0, 1]))), corrupt);
    });

    test('a repeat with nothing before it', () {
      // 0 is "0" and 16 is "1".
      final m = member((b) {
        dynamicHeader(b, [1, 0, 0, 1]);
        b.code(1, 1);
      });
      expect(refusalOf(m), corrupt);
    });

    test('repeats past the number of codes, and no end of block', () {
      // 0 is "0" and 18 (11 to 138 zeros) is "1"; 258 lengths in all.
      List<int> zeros(List<int> runs) => member((b) {
        dynamicHeader(b, [0, 0, 1, 1]);
        for (final run in runs) {
          b
            ..code(1, 1)
            ..write(run - 11, 7);
        }
      });
      expect(refusalOf(zeros([138, 138])), corrupt);
      expect(refusalOf(zeros([138, 120])), corrupt);
    });

    test('zero runs of the short form', () {
      // 0 is "0" and 17 (3 to 10 zeros) is "1": 26 runs of 10 overshoot.
      final m = member((b) {
        dynamicHeader(b, [0, 1, 0, 1]);
        for (var i = 0; i < 26; i++) {
          b
            ..code(1, 1)
            ..write(7, 3);
        }
      });
      expect(refusalOf(m), corrupt);
    });
  });

  test('the exception names only the refusal', () {
    expect(
      const GzipMemberException(ContainerRefusal.tooLarge).toString(),
      'GzipMemberException(tooLarge)',
    );
  });
}
