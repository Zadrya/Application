// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:typed_data';

/// The gzip header of a member with no flags, as compressJson writes it.
const gzipHeader = [0x1f, 0x8b, 8, 0, 0, 0, 0, 0, 0, 255];

/// A deflate stream of [length] zero bytes, as one gzip member with a fixed
/// Huffman block: one literal 0, then copies of 258 bytes at distance 1,
/// then the remaining literals. About 13 bits per 258 bytes, so 2^28 bytes
/// take under 2 MB. The CRC is left at 0: the cap stops the reader first.
Uint8List zerosMember(int length) {
  final out = BytesBuilder(copy: false)..add(gzipHeader);
  final bits = BitWriter()
    ..write(1, 1) // BFINAL
    ..write(1, 2) // fixed Huffman
    ..code(0x30, 8); // literal 0
  var left = length - 1;
  for (; left >= 258; left -= 258) {
    bits
      ..code(0xc5, 8) // length 258 (symbol 285)
      ..code(0, 5); // distance 1
  }
  for (; left > 0; left--) {
    bits.code(0x30, 8);
  }
  bits.code(0, 7); // end of block
  out
    ..add(bits.done())
    ..add([0, 0, 0, 0]);
  final size = ByteData(4)..setUint32(0, length & 0xffffffff, Endian.little);
  out.add(size.buffer.asUint8List());
  return out.takeBytes();
}

/// Writes deflate's bits, least significant first, and Huffman codes most
/// significant bit first (RFC 1951, 3.1.1).
final class BitWriter {
  final BytesBuilder _out = BytesBuilder(copy: false);
  final Uint8List _chunk = Uint8List(1 << 16);
  int _used = 0;
  int _buffer = 0;
  int _count = 0;

  /// Writes the [count] low bits of [value], least significant first.
  void write(int value, int count) {
    _buffer |= value << _count;
    _count += count;
    while (_count >= 8) {
      _chunk[_used++] = _buffer & 0xff;
      if (_used == _chunk.length) {
        _out.add(Uint8List.fromList(_chunk));
        _used = 0;
      }
      _buffer >>= 8;
      _count -= 8;
    }
  }

  /// Writes a Huffman [code] of [length] bits, most significant first.
  void code(int code, int length) {
    var reversed = 0;
    for (var i = 0; i < length; i++) {
      reversed |= (code >> i & 1) << (length - 1 - i);
    }
    write(reversed, length);
  }

  /// Pads the last byte with zeros and returns the bytes.
  Uint8List done() {
    if (_count > 0) write(0, 8 - _count);
    _out.add(Uint8List.sublistView(_chunk, 0, _used));
    return _out.takeBytes();
  }
}
