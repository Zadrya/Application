// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:convert';
import 'dart:io' show gzip;
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:cryptography/dart.dart';
import 'package:meta/meta.dart';
import 'package:zadrya/features/backup/data/gzip_member.dart';
import 'package:zadrya/features/backup/domain/container_header.dart';

/// A `.zadrya` container this app refuses to open or to write, with the
/// [refusal] only: never the password, the key or any of the content.
final class ContainerException implements Exception {
  /// Refuses with [refusal].
  const new(this.refusal);

  /// Why the container is refused.
  final ContainerRefusal refusal;

  @override
  String toString() => 'ContainerException(${refusal.name})';
}

/// Runs a computation, in another isolate by default ([Isolate.run]).
typedef ContainerRunner = Future<R> Function<R>(
  FutureOr<R> Function() computation,
);

/// Seals the export JSON into a `.zadrya` file and opens one again
/// (docs/adr/0039-export-kdf-and-cipher.md,
/// docs/adr/0040-export-file-layout-and-versioning.md).
///
/// Argon2id is `DartArgon2id` and the cipher `DartAesGcm.with256bits()`,
/// chosen by name, never `Cryptography.instance`. The key derivation, the
/// cipher and the gzip work run through [ContainerRunner], another isolate
/// by default, so the UI never waits on them.
final class ZadryaContainer {
  /// A container with a fresh salt and nonce from [random] for every seal
  /// (`Random.secure()`, the operating system's generator, by default; tests
  /// fix it only to reproduce the vectors).
  ///
  /// Tests replace how the opened plaintext is decompressed, to fail there.
  new({
    Random? random,
    @visibleForTesting this._run = Isolate.run,
    @visibleForTesting this._decompress = decompressMember,
  }) : _random = random ?? Random.secure();

  final Random _random;
  final ContainerRunner _run;
  final Uint8List Function(Uint8List plaintext) _decompress;

  /// Compresses [json] as one gzip member and seals it with [password],
  /// using the export parameters, a fresh 16-byte salt and a fresh 12-byte
  /// nonce. Refuses ([ContainerRefusal.tooLarge]) what its own reader would
  /// refuse: a document over [maxPlaintextLength], or a sealed file over
  /// [maxContainerFileLength], checked before any key derivation.
  Future<Uint8List> seal(Uint8List json, String password) async {
    if (json.length > maxPlaintextLength) {
      throw const ContainerException(ContainerRefusal.tooLarge);
    }
    final header = ContainerHeader.forExport(
      salt: _randomBytes(ContainerHeader.saltLength),
      nonce: _randomBytes(ContainerHeader.nonceLength),
    );
    return await _run(() => _seal(header, compressJson(json), password));
  }

  /// Seals [plaintext], taken as it is, under [header]: the vectors fix the
  /// gzip bytes, the parameters, the salt and the nonce.
  @visibleForTesting
  Future<Uint8List> sealPlaintext(
    ContainerHeader header,
    Uint8List plaintext,
    String password,
  ) => _run(() => _seal(header, plaintext, password));

  /// Opens [file] with [password] and returns the JSON bytes, or throws a
  /// [ContainerException] with the first refusal of ADR 0040 (Reading order
  /// and refusals): the header's, before any key derivation, then
  /// [ContainerRefusal.authenticationFailed], then
  /// [ContainerRefusal.corruptPlaintext] or [ContainerRefusal.tooLarge].
  /// The document inside is not parsed here. An [OutOfMemoryError] is thrown as
  /// it is: it says nothing about the file.
  ///
  /// The caller must already have refused a file over
  /// [maxContainerFileLength] without reading it (docs/SPEC.md, Import
  /// flow, step 1; docs/adr/0044-export-and-import-files.md): this method
  /// trusts the length of [file].
  Future<Uint8List> open(Uint8List file, String password) async {
    final header = switch (ContainerHeader.decode(file)) {
      HeaderRefused(:final refusal) => throw ContainerException(refusal),
      HeaderAccepted(:final header) => header,
    };
    // Not this object, which the closure would send to the other isolate.
    final decompress = _decompress;
    return await _run(() => _open(header, file, password, decompress));
  }

  Uint8List _randomBytes(int length) => Uint8List.fromList([
    for (var i = 0; i < length; i++) _random.nextInt(256),
  ]);
}

/// [json] as exactly one gzip member, with no file name, no comment, a
/// modification time of 0 and the "unknown" operating system byte, so the
/// header says nothing about the device (ADR 0040, Plaintext).
@visibleForTesting
Uint8List compressJson(Uint8List json) {
  return Uint8List.fromList(gzip.encode(json))
    ..fillRange(4, 8, 0) // MTIME
    ..[9] = 255; // OS: unknown, instead of the platform zlib was built for
}

/// The JSON bytes of [plaintext], which must be exactly one gzip member that
/// decompresses to at most [maxPlaintextLength] bytes.
///
/// [scanGzipMember] finds the end of the member and counts its output
/// first, stopping at the cap; `dart:io` then decompresses exactly that
/// member and checks its CRC.
@visibleForTesting
Uint8List decompressMember(Uint8List plaintext) {
  final int length;
  try {
    length = scanGzipMember(plaintext);
  } on GzipMemberException catch (error) {
    throw ContainerException(error.refusal);
  }
  final List<int> json;
  try {
    json = gzip.decode(plaintext);
  } on FormatException {
    throw const ContainerException(ContainerRefusal.corruptPlaintext);
  }
  if (json.length != length) {
    throw const ContainerException(ContainerRefusal.corruptPlaintext);
  }
  return json is Uint8List ? json : Uint8List.fromList(json);
}

Future<Uint8List> _seal(
  ContainerHeader header,
  Uint8List plaintext,
  String password,
) async {
  if (ContainerHeader.minimumFileLength + plaintext.length >
      maxContainerFileLength) {
    throw const ContainerException(ContainerRefusal.tooLarge);
  }
  final aad = header.encode();
  final key = await _deriveKey(header, password);
  try {
    final box = await DartAesGcm.with256bits().encrypt(
      plaintext,
      secretKey: key,
      nonce: header.nonce,
      aad: aad,
    );
    return Uint8List.fromList([...aad, ...box.cipherText, ...box.mac.bytes]);
  } finally {
    key.destroy();
  }
}

Future<Uint8List> _open(
  ContainerHeader header,
  Uint8List file,
  String password,
  Uint8List Function(Uint8List plaintext) decompress,
) async {
  final tagAt = file.length - ContainerHeader.tagLength;
  final box = SecretBox(
    Uint8List.sublistView(file, ContainerHeader.length, tagAt),
    nonce: header.nonce,
    mac: Mac(Uint8List.sublistView(file, tagAt)),
  );
  final key = await _deriveKey(header, password);
  final List<int> plaintext;
  try {
    plaintext = await DartAesGcm.with256bits().decrypt(
      box,
      secretKey: key,
      aad: Uint8List.sublistView(file, 0, ContainerHeader.length),
    );
  } on SecretBoxAuthenticationError {
    throw const ContainerException(ContainerRefusal.authenticationFailed);
  } finally {
    key.destroy();
  }
  try {
    return decompress(
      plaintext is Uint8List ? plaintext : Uint8List.fromList(plaintext),
    );
  } on ContainerException {
    rethrow;
    // The tag verified, so the password is right and any other failure is
    // the file's: typed, or the caller would take it for one to try again
    // (docs/adr/0048-import-detection-and-reading.md, Unexpected failures).
  } catch (error) {
    // Except the device's limit: a user told that a good backup is damaged
    // could delete it.
    if (error is OutOfMemoryError) rethrow;
    throw const ContainerException(ContainerRefusal.corruptPlaintext);
  }
}

/// The AES-256 key: Argon2id over the password's UTF-8 bytes as typed (no
/// normalization, ADR 0039). The password bytes are overwritten once the
/// key is derived; the caller destroys the key after use. Dart cannot wipe
/// the password string itself (ADR 0039, Keys and passwords in memory).
Future<SecretKeyData> _deriveKey(
  ContainerHeader header,
  String password,
) async {
  final passwordKey = SecretKeyData(
    utf8.encode(password),
    overwriteWhenDestroyed: true,
  );
  try {
    final derived = await DartArgon2id(
      memory: header.memoryKiB,
      iterations: header.iterations,
      parallelism: header.parallelism,
      hashLength: ContainerHeader.keyLength,
    ).deriveKey(secretKey: passwordKey, nonce: header.salt);
    return SecretKeyData(
      await derived.extractBytes(),
      overwriteWhenDestroyed: true,
    );
  } finally {
    passwordKey.destroy();
  }
}
