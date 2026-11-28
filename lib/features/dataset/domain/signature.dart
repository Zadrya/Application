// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:cryptography/dart.dart';
import 'package:meta/meta.dart';
import 'package:zadrya/features/dataset/domain/dataset_rejection.dart';

/// Length of an Ed25519 signature.
const signatureLength = 64;

/// Length of an Ed25519 public key.
const publicKeyLength = 32;

/// The spec pins two public keys, so they can be rotated: the current one
/// and, during a rotation, the next one.
const maxPinnedKeys = 2;

// 88 base64 characters and one line feed.
const _signatureFileLength = 89;

final _base64Alphabet = RegExp(r'^[A-Za-z0-9+/=]{88}$');

/// Returns the 64 signature bytes of the content of `substances.json.sig`.
///
/// Exactly one spelling is accepted, as `decode_signature` in Zadrya/Data:
/// 88 characters of the standard base64 alphabet (padding included) and one
/// line feed. Dart's decoder is lenient (it takes the URL-safe alphabet and
/// unused bits), so the result is encoded again and must give back the same
/// characters. Anything else throws [SignatureFormatException].
Uint8List decodeSignatureFile(List<int> encoded) {
  if (encoded.length != _signatureFileLength) {
    throw SignatureFormatException(
      'a signature file is $_signatureFileLength bytes (88 base64 characters '
      'and one line feed), found ${encoded.length} bytes',
    );
  }
  if (encoded.last != 0x0A) {
    throw const SignatureFormatException(
      'a signature file ends with one line feed',
    );
  }
  final text = String.fromCharCodes(encoded, 0, encoded.length - 1);
  if (!_base64Alphabet.hasMatch(text)) {
    throw const SignatureFormatException(
      'the signature is not standard base64',
    );
  }
  final Uint8List signature;
  try {
    signature = base64.decode(text);
  } on FormatException {
    throw const SignatureFormatException(
      'the signature is not standard base64',
    );
  }
  if (signature.length != signatureLength || base64.encode(signature) != text) {
    throw const SignatureFormatException(
      'the signature is not the canonical base64 of 64 bytes',
    );
  }
  return signature;
}

/// The eight points of small order of the curve, as the y coordinate of
/// their encoding (the top bit, the sign of x, cleared before comparing). The
/// last two are the non-canonical spellings of y = 0 and y = 1 (p and p + 1).
/// With such a key pinned, a fixed signature verifies for every message or a
/// large share of them. The list is libsodium's and Zadrya/Data's
/// (`_SMALL_ORDER_Y` in `zadrya_data.signing`).
const _smallOrderY = [
  '0000000000000000000000000000000000000000000000000000000000000000',
  '0100000000000000000000000000000000000000000000000000000000000000',
  '26e8958fc2b227b045c3f489f2ef98f0d5dfac05d3c63339b13802886d53fc05',
  'c7176a703d4dd84fba3c0b760d10670f2a2053fa2c39ccc64ec7fd7792ac037a',
  'ecffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff7f',
  'edffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff7f',
  'eeffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff7f',
];

/// Whether the 32 bytes encode one of the eight points of small order.
bool isSmallOrder(List<int> raw) {
  if (raw.length != publicKeyLength) return false;
  final y = [...raw.take(31), raw[31] & 0x7F];
  final hex = y.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  return _smallOrderY.contains(hex);
}

/// A public key that dataset signatures are accepted from, with the name it
/// is pinned under (Zadrya/Data `keys/<name>.pem`).
@immutable
final class PinnedKey {
  /// Creates a pinned key from the raw 32 bytes of the key (RFC 8032), as
  /// `PinnedKey.raw` gives them in Zadrya/Data. A key of another length or
  /// a point of small order throws [PinnedKeyRejectedException].
  new(this.name, List<int> raw) : raw = Uint8List.fromList(raw) {
    _check(name, this.raw);
  }

  /// Creates a pinned key from the standard base64 of its 32 bytes.
  factory fromBase64(String name, String encoded) {
    final Uint8List raw;
    try {
      raw = base64.decode(encoded);
    } on FormatException {
      throw PinnedKeyRejectedException('the pinned key $name is not base64');
    }
    if (base64.encode(raw) != encoded) {
      throw PinnedKeyRejectedException(
        'the pinned key $name is not canonical base64',
      );
    }
    return PinnedKey(name, raw);
  }

  /// The name the key is pinned under.
  final String name;

  /// The 32 bytes of the key.
  final Uint8List raw;

  /// The standard base64 of the 32 bytes.
  String get base64Text => base64.encode(raw);

  static void _check(String name, Uint8List raw) {
    if (raw.length != publicKeyLength) {
      throw PinnedKeyRejectedException(
        'the pinned key $name is $publicKeyLength bytes in Ed25519, '
        'found ${raw.length} bytes',
      );
    }
    if (isSmallOrder(raw)) {
      throw PinnedKeyRejectedException(
        'the pinned key $name is a point of small order, not a real Ed25519 '
        'public key: signatures can be forged for it',
      );
    }
  }

  @override
  bool operator ==(Object other) =>
      other is PinnedKey &&
      other.name == name &&
      other.base64Text == base64Text;

  @override
  int get hashCode => Object.hash(name, base64Text);
}

/// Returns the pinned key whose Ed25519 signature of the exact [data] bytes
/// [signature] is, mirroring `verify` in Zadrya/Data.
///
/// Throws, in this order of checks:
/// - [NoPinnedKeysException] when [keys] is empty;
/// - [TooManyPinnedKeysException] for more than [maxPinnedKeys];
/// - [SignatureFormatException] when the signature is not 64 bytes, checked
///   before the verifier, which throws on another length;
/// - [PinnedKeyRejectedException] for a point of small order (checked again
///   here, wherever a key enters) or the same key pinned twice, as
///   `load_public_keys` refuses it;
/// - [SignatureMismatchException] when no key verifies.
///
/// Verification is pure Ed25519 (RFC 8032, no prehash) by the pure Dart
/// implementation of `cryptography`, which also refuses an S that is not
/// below the group order.
Future<PinnedKey> verifySignature(
  List<int> data,
  List<int> signature,
  List<PinnedKey> keys,
) async {
  if (keys.isEmpty) {
    throw const NoPinnedKeysException(
      'no pinned public key, so nothing can be verified',
    );
  }
  if (keys.length > maxPinnedKeys) {
    throw TooManyPinnedKeysException(
      '${keys.length} public keys are pinned, at most $maxPinnedKeys are '
      'accepted',
    );
  }
  if (signature.length != signatureLength) {
    throw SignatureFormatException(
      'an Ed25519 signature is $signatureLength bytes, found '
      '${signature.length} bytes',
    );
  }
  final seen = <String, String>{};
  for (final key in keys) {
    PinnedKey._check(key.name, key.raw);
    final earlier = seen[key.base64Text];
    if (earlier != null) {
      throw PinnedKeyRejectedException(
        'the pinned keys $earlier and ${key.name} are the same public key',
      );
    }
    seen[key.base64Text] = key.name;
  }
  final algorithm = DartEd25519();
  for (final key in keys) {
    final valid = await algorithm.verify(
      data,
      signature: Signature(
        signature,
        publicKey: SimplePublicKey(key.raw, type: KeyPairType.ed25519),
      ),
    );
    if (valid) return key;
  }
  throw SignatureMismatchException(
    'the signature does not verify with any pinned key '
    '(${keys.map((k) => k.name).join(', ')}): the data or the signature was '
    'altered, or it was signed with a key that is not pinned',
  );
}
