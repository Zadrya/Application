// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:typed_data';

import 'package:zadrya/features/backup/domain/container_header.dart';

/// Why [scanGzipMember] refuses a plaintext.
final class GzipMemberException implements Exception {
  /// Refuses with [refusal], [ContainerRefusal.corruptPlaintext] or
  /// [ContainerRefusal.tooLarge].
  const new(this.refusal);

  /// The refusal.
  final ContainerRefusal refusal;

  @override
  String toString() => 'GzipMemberException(${refusal.name})';
}

/// Checks that [bytes] is exactly one gzip member (RFC 1952) whose deflate
/// stream (RFC 1951) decompresses to at most [cap] bytes, and returns that
/// length.
///
/// `dart:io`'s decoder reads a second member as part of the first, accepts a
/// truncated stream and ignores some trailing bytes, so it cannot tell where
/// the first member ends (docs/adr/0040-export-file-layout-and-versioning.md,
/// Reading order and refusals). This walks the Huffman codes without writing
/// any output: it finds the end of the deflate stream, refuses anything but
/// the 8-byte trailer after it, checks the trailer's length, and stops with
/// [ContainerRefusal.tooLarge] as soon as the count passes [cap], before any
/// buffer is allocated. The bytes themselves and the CRC are then checked by
/// `dart:io` decompressing exactly this member.
int scanGzipMember(Uint8List bytes, {int cap = maxPlaintextLength}) {
  final reader = _BitReader(bytes)..skipGzipHeader();
  var produced = 0;
  void grow(int count) {
    produced += count;
    if (produced > cap) {
      throw const GzipMemberException(ContainerRefusal.tooLarge);
    }
  }

  bool last;
  do {
    last = reader.bits(1) == 1;
    switch (reader.bits(2)) {
      case 0:
        grow(reader.storedBlock());
      case 1:
        reader.codes(_fixedLiterals, _fixedDistances, produced, grow);
      case 2:
        final (literals, distances) = reader.dynamicTables();
        reader.codes(literals, distances, produced, grow);
      default:
        throw _corrupt;
    }
  } while (!last);

  final trailerAt = reader.byteAligned();
  if (bytes.length != trailerAt + 8) throw _corrupt;
  final size = ByteData.sublistView(
    bytes,
    trailerAt + 4,
  ).getUint32(0, Endian.little);
  if (size != produced & 0xffffffff) throw _corrupt;
  return produced;
}

const _corrupt = GzipMemberException(ContainerRefusal.corruptPlaintext);

/// A canonical Huffman code, decoded bit by bit as in zlib's `puff.c`.
final class _Huffman {
  new(List<int> lengths) : counts = List.filled(16, 0) {
    for (final length in lengths) {
      counts[length]++;
    }
    var left = 1;
    for (var length = 1; length < 16; length++) {
      left = (left << 1) - counts[length];
      // An over-subscribed code is ambiguous: zlib refuses it too.
      if (left < 0) throw _corrupt;
    }
    final offsets = List.filled(16, 0);
    for (var length = 1; length < 15; length++) {
      offsets[length + 1] = offsets[length] + counts[length];
    }
    symbols = List.filled(offsets[15] + counts[15], 0);
    for (var symbol = 0; symbol < lengths.length; symbol++) {
      final length = lengths[symbol];
      if (length != 0) symbols[offsets[length]++] = symbol;
    }
  }

  /// How many codes have each length, 0 to 15.
  final List<int> counts;

  /// The symbols in code order.
  late final List<int> symbols;
}

final _fixedLiterals = _Huffman([
  for (var i = 0; i < 144; i++) 8,
  for (var i = 144; i < 256; i++) 9,
  for (var i = 256; i < 280; i++) 7,
  for (var i = 280; i < 288; i++) 8,
]);
final _fixedDistances = _Huffman(List.filled(30, 5));

const _lengthBase = [
  3, 4, 5, 6, 7, 8, 9, 10, 11, 13, 15, 17, 19, 23, 27, 31, //
  35, 43, 51, 59, 67, 83, 99, 115, 131, 163, 195, 227, 258,
];
const _lengthExtra = [
  0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2, //
  3, 3, 3, 3, 4, 4, 4, 4, 5, 5, 5, 5, 0,
];
const _distanceBase = [
  1, 2, 3, 4, 5, 7, 9, 13, 17, 25, 33, 49, 65, 97, 129, 193, //
  257, 385, 513, 769, 1025, 1537, 2049, 3073, 4097, 6145, 8193, 12289,
  16385, 24577,
];
const _distanceExtra = [
  0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6, //
  7, 7, 8, 8, 9, 9, 10, 10, 11, 11, 12, 12, 13, 13,
];
const _codeLengthOrder = [
  16,
  17,
  18,
  0,
  8,
  7,
  9,
  6,
  10,
  5,
  11,
  4,
  12,
  3,
  13,
  2,
  14,
  1,
  15,
];

final class _BitReader {
  new(this.bytes);

  final Uint8List bytes;
  int position = 0;
  int buffer = 0;
  int count = 0;

  int byte() {
    if (position >= bytes.length) throw _corrupt;
    return bytes[position++];
  }

  int bits(int need) {
    while (count < need) {
      buffer |= byte() << count;
      count += 8;
    }
    final value = buffer & ((1 << need) - 1);
    buffer >>= need;
    count -= need;
    return value;
  }

  /// The position of the next whole byte, dropping the bits left in the
  /// current one.
  int byteAligned() {
    buffer = 0;
    count = 0;
    return position;
  }

  void skipGzipHeader() {
    if (byte() != 0x1f || byte() != 0x8b || byte() != 8) throw _corrupt;
    final flags = byte();
    if (flags & 0xe0 != 0) throw _corrupt;
    position += 6; // MTIME, XFL, OS
    if (flags & 0x04 != 0) position += byte() | byte() << 8; // FEXTRA
    if (flags & 0x08 != 0) while (byte() != 0) {} // FNAME
    if (flags & 0x10 != 0) while (byte() != 0) {} // FCOMMENT
    if (flags & 0x02 != 0) position += 2; // FHCRC
    if (position > bytes.length) throw _corrupt;
  }

  int storedBlock() {
    byteAligned();
    final length = byte() | byte() << 8;
    final complement = byte() | byte() << 8;
    if (length != ~complement & 0xffff) throw _corrupt;
    position += length;
    if (position > bytes.length) throw _corrupt;
    return length;
  }

  int decode(_Huffman code) {
    var value = 0;
    var first = 0;
    var index = 0;
    for (var length = 1; length < 16; length++) {
      value |= bits(1);
      final n = code.counts[length];
      if (value - n < first) return code.symbols[index + value - first];
      index += n;
      first = (first + n) << 1;
      value <<= 1;
    }
    // A code the table does not assign (an incomplete code).
    throw _corrupt;
  }

  (_Huffman, _Huffman) dynamicTables() {
    final literalCount = bits(5) + 257;
    final distanceCount = bits(5) + 1;
    final codeLengthCount = bits(4) + 4;
    if (literalCount > 286 || distanceCount > 30) throw _corrupt;
    final codeLengths = List.filled(19, 0);
    for (var i = 0; i < codeLengthCount; i++) {
      codeLengths[_codeLengthOrder[i]] = bits(3);
    }
    final codeLengthCode = _Huffman(codeLengths);
    final lengths = <int>[];
    final total = literalCount + distanceCount;
    while (lengths.length < total) {
      final symbol = decode(codeLengthCode);
      if (symbol < 16) {
        lengths.add(symbol);
        continue;
      }
      final int repeated;
      final int times;
      switch (symbol) {
        case 16:
          if (lengths.isEmpty) throw _corrupt;
          repeated = lengths.last;
          times = 3 + bits(2);
        case 17:
          repeated = 0;
          times = 3 + bits(3);
        default:
          repeated = 0;
          times = 11 + bits(7);
      }
      if (lengths.length + times > total) throw _corrupt;
      for (var i = 0; i < times; i++) {
        lengths.add(repeated);
      }
    }
    // Without a code for the end of the block the block never ends.
    if (lengths[256] == 0) throw _corrupt;
    return (
      _Huffman(lengths.sublist(0, literalCount)),
      _Huffman(lengths.sublist(literalCount)),
    );
  }

  /// Walks one Huffman-coded block, from [producedBefore] bytes of output,
  /// calling [grow] with the bytes each symbol writes.
  void codes(
    _Huffman literals,
    _Huffman distances,
    int producedBefore,
    void Function(int count) grow,
  ) {
    var produced = producedBefore;
    while (true) {
      final symbol = decode(literals);
      if (symbol < 256) {
        grow(1);
        produced++;
      } else if (symbol == 256) {
        return;
      } else {
        final index = symbol - 257;
        if (index >= _lengthBase.length) throw _corrupt;
        final length = _lengthBase[index] + bits(_lengthExtra[index]);
        final code = decode(distances);
        if (code >= _distanceBase.length) throw _corrupt;
        final distance = _distanceBase[code] + bits(_distanceExtra[code]);
        if (distance > produced) throw _corrupt;
        grow(length);
        produced += length;
      }
    }
  }
}
