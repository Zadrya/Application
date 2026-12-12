// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';

import 'package:cryptography/dart.dart';

/// Identifiers for the records an import creates, derived from the input so
/// the same file always maps to the same ids
/// (docs/adr/0042-pwj-import-mapping.md, Identifiers).
///
/// Each id is a UUIDv7 (RFC 9562, section 5.7): the first 48 bits are the
/// record's own instant in milliseconds (clamped to the UUIDv7 range, so a
/// record before 1970 gets 0), and the 74 other bits are the first bits of
/// SHA-256(`seed` + `0x00` + the UTF-8 of the record's `key`). The import
/// seeds it with the SHA-256 of the file ([PwjIds.forFile]): importing the
/// same file twice gives the same ids, which the merge deduplicates by id
/// (docs/SPEC.md, Import flow, step 6), and two files never share an id
/// unless their bytes match. The keys are unique within one file.
final class PwjIds {
  /// A generator seeded with [seed]; tests pass a fixed one.
  new(List<int> seed) : _seed = List.unmodifiable(seed);

  /// A generator seeded with the SHA-256 of the file's [bytes].
  factory forFile(List<int> bytes) =>
      PwjIds(const DartSha256().hashSync(bytes).bytes);

  final List<int> _seed;

  /// The id of the record named [key], created at [at].
  String id(String key, DateTime at) {
    final millis = at.millisecondsSinceEpoch.clamp(0, (1 << 48) - 1);
    final digest = const DartSha256().hashSync([
      ..._seed,
      0,
      ...utf8.encode(key),
    ]).bytes;
    final bytes = List<int>.filled(16, 0);
    for (var i = 0; i < 6; i++) {
      bytes[i] = (millis >> (8 * (5 - i))) & 0xff;
    }
    for (var i = 6; i < 16; i++) {
      bytes[i] = digest[i - 6];
    }
    bytes[6] = 0x70 | (bytes[6] & 0x0f); // version 7
    bytes[8] = 0x80 | (bytes[8] & 0x3f); // variant 10
    final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
        '${hex.substring(12, 16)}-${hex.substring(16, 20)}-'
        '${hex.substring(20)}';
  }
}
