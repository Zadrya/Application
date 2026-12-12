// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:typed_data';

/// Why a `.zadrya` container is refused, in the order a reader checks
/// (docs/adr/0040-export-file-layout-and-versioning.md, Reading order and
/// refusals). The refusals of the document inside (`invalidJson`,
/// `newerFormat`, the schema) belong to the export document, not here.
enum ContainerRefusal {
  /// The first `min(4, length)` bytes are not those of `ZDRY`: the file may
  /// be JSON, which the import detects next.
  notZadrya,

  /// Shorter than the header and the tag (61 bytes).
  truncated,

  /// Made by a newer Zadrya: container version above 1.
  newerContainer,

  /// Container version 0, an unknown KDF or cipher id, or a reserved byte
  /// that is not 0.
  unsupportedHeader,

  /// Argon2id parameters outside the bounds of ADR 0039, refused before any
  /// key derivation.
  parametersOutOfRange,

  /// The tag does not verify: a wrong password or a damaged file, which GCM
  /// cannot tell apart (ADR 0039).
  authenticationFailed,

  /// The plaintext is not exactly one valid gzip member.
  corruptPlaintext,

  /// The plaintext would decompress to more than [maxPlaintextLength] bytes.
  tooLarge,
}

/// The most bytes the gzip member may decompress to (ADR 0040, Plaintext).
const int maxPlaintextLength = 1 << 28;

/// The largest file the import reads: 50 MB (docs/SPEC.md, Import flow,
/// step 1; docs/adr/0044-export-and-import-files.md), counted in decimal
/// megabytes, the smaller reading, so an export never exceeds the cap
/// whichever way it is read.
const int maxContainerFileLength = 50 * 1000 * 1000;

/// The result of [ContainerHeader.decode].
sealed class HeaderDecoding {
  /// Base constructor.
  const new();
}

/// The header is one this app can open; the tag is not checked yet.
final class HeaderAccepted extends HeaderDecoding {
  /// Accepts [header].
  const new(this.header);

  /// The decoded header.
  final ContainerHeader header;
}

/// The header is refused before any key derivation.
final class HeaderRefused extends HeaderDecoding {
  /// Refuses with [refusal].
  const new(this.refusal);

  /// Why the header is refused.
  final ContainerRefusal refusal;
}

/// The 45-byte header of a `.zadrya` file, version 1
/// (docs/adr/0040-export-file-layout-and-versioning.md, Container layout),
/// with the Argon2id parameters of docs/adr/0039-export-kdf-and-cipher.md.
/// All integers are big-endian, and the whole header is the AAD.
final class ContainerHeader {
  /// A header with parameters a reader accepts. Throws [ArgumentError]
  /// otherwise, so nothing writes a file its own reader would refuse.
  new({
    required this.memoryKiB,
    required this.iterations,
    required this.parallelism,
    required Uint8List salt,
    required Uint8List nonce,
  }) : salt = Uint8List.fromList(salt),
       nonce = Uint8List.fromList(nonce) {
    if (salt.length != saltLength) {
      throw ArgumentError.value(salt.length, 'salt', 'must be 16 bytes');
    }
    if (nonce.length != nonceLength) {
      throw ArgumentError.value(nonce.length, 'nonce', 'must be 12 bytes');
    }
    if (!parametersInRange(memoryKiB, iterations, parallelism)) {
      throw ArgumentError('Argon2id parameters outside the reader bounds');
    }
  }

  /// A header with the parameters every export writes (ADR 0039).
  factory forExport({required Uint8List salt, required Uint8List nonce}) =>
      ContainerHeader(
        memoryKiB: exportMemoryKiB,
        iterations: exportIterations,
        parallelism: exportParallelism,
        salt: salt,
        nonce: nonce,
      );

  /// The header's length in bytes, all of it the AAD.
  static const int length = 45;

  /// The GCM tag's length, at the end of the file.
  static const int tagLength = 16;

  /// A header and a tag: anything shorter is `truncated`.
  static const int minimumFileLength = length + tagLength;

  /// The Argon2id salt's length.
  static const int saltLength = 16;

  /// The AES-GCM nonce's length.
  static const int nonceLength = 12;

  /// The derived key's length: an AES-256 key.
  static const int keyLength = 32;

  /// The only container version this app reads and writes.
  static const int containerVersion = 1;

  /// KDF id 1: Argon2id v1.3 with a 32-byte key.
  static const int argon2idKdf = 1;

  /// Cipher id 1: AES-256-GCM, 12-byte nonce, 16-byte tag.
  static const int aes256GcmCipher = 1;

  /// The memory every export uses, in KiB (64 MiB).
  static const int exportMemoryKiB = 65536;

  /// The iterations every export uses.
  static const int exportIterations = 3;

  /// The lanes every export uses.
  static const int exportParallelism = 1;

  /// The most memory a reader accepts, in KiB (ADR 0039, Reading): the
  /// lowest bounds are the export parameters, the highest stop a crafted
  /// header from exhausting memory or time.
  static const int maxMemoryKiB = 262144;

  /// The most iterations a reader accepts.
  static const int maxIterations = 10;

  /// The most lanes a reader accepts.
  static const int maxParallelism = 4;

  /// The magic, `ZDRY` in ASCII.
  static const List<int> magic = [0x5a, 0x44, 0x52, 0x59];

  /// Argon2id memory, in KiB.
  final int memoryKiB;

  /// Argon2id iterations (t).
  final int iterations;

  /// Argon2id lanes (p).
  final int parallelism;

  /// The 16-byte salt, fresh for every export.
  final Uint8List salt;

  /// The 12-byte nonce, fresh for every export.
  final Uint8List nonce;

  /// Whether the parameters are inside the reader's bounds, inclusive.
  static bool parametersInRange(int memoryKiB, int iterations, int lanes) =>
      memoryKiB >= exportMemoryKiB &&
      memoryKiB <= maxMemoryKiB &&
      iterations >= exportIterations &&
      iterations <= maxIterations &&
      lanes >= exportParallelism &&
      lanes <= maxParallelism;

  /// Reads the header at the start of [file] and checks, in this order:
  /// the magic (only as many bytes as the file has, up to 4, so a short
  /// JSON file such as `{}` is not called truncated), the length, the
  /// container version, the ids and the reserved byte, then the parameter
  /// bounds. Nothing here needs the password.
  static HeaderDecoding decode(Uint8List file) {
    final prefix = file.length < magic.length ? file.length : magic.length;
    for (var i = 0; i < prefix; i++) {
      if (file[i] != magic[i]) {
        return const HeaderRefused(ContainerRefusal.notZadrya);
      }
    }
    if (file.length < minimumFileLength) {
      return const HeaderRefused(ContainerRefusal.truncated);
    }
    final view = ByteData.sublistView(file, 0, length);
    final version = view.getUint8(4);
    if (version > containerVersion) {
      return const HeaderRefused(ContainerRefusal.newerContainer);
    }
    if (version != containerVersion ||
        view.getUint8(5) != argon2idKdf ||
        view.getUint8(6) != aes256GcmCipher ||
        view.getUint8(16) != 0) {
      return const HeaderRefused(ContainerRefusal.unsupportedHeader);
    }
    final memoryKiB = view.getUint32(7);
    final iterations = view.getUint32(11);
    final parallelism = view.getUint8(15);
    if (!parametersInRange(memoryKiB, iterations, parallelism)) {
      return const HeaderRefused(ContainerRefusal.parametersOutOfRange);
    }
    return HeaderAccepted(
      ContainerHeader(
        memoryKiB: memoryKiB,
        iterations: iterations,
        parallelism: parallelism,
        salt: Uint8List.sublistView(file, 17, 33),
        nonce: Uint8List.sublistView(file, 33, length),
      ),
    );
  }

  /// The 45 bytes of this header.
  Uint8List encode() {
    final bytes = Uint8List(length)..setAll(0, magic);
    ByteData.sublistView(bytes)
      ..setUint8(4, containerVersion)
      ..setUint8(5, argon2idKdf)
      ..setUint8(6, aes256GcmCipher)
      ..setUint32(7, memoryKiB)
      ..setUint32(11, iterations)
      ..setUint8(15, parallelism)
      ..setUint8(16, 0);
    bytes
      ..setAll(17, salt)
      ..setAll(33, nonce);
    return bytes;
  }
}
