// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:cryptography/dart.dart';
import 'package:zadrya/features/dataset/domain/signature.dart';

/// A throwaway Ed25519 key made in memory for one test. No private key is
/// ever written to disk or committed (Zadrya/Data ADR 3).
final class TestSigner {
  new _(this.name, this._keyPair, this.pinned);

  /// Makes a new key pair, pinned under [name].
  static Future<TestSigner> generate(String name) async {
    final keyPair = await DartEd25519().newKeyPair();
    final public = await keyPair.extractPublicKey();
    return TestSigner._(name, keyPair, PinnedKey(name, public.bytes));
  }

  /// The name the public key is pinned under.
  final String name;

  final SimpleKeyPair _keyPair;

  /// The public key, pinned.
  final PinnedKey pinned;

  /// The 64-byte signature of [data].
  Future<Uint8List> sign(List<int> data) async {
    final signature = await DartEd25519().sign(data, keyPair: _keyPair);
    return Uint8List.fromList(signature.bytes);
  }

  /// The content of `substances.json.sig` for [data].
  Future<Uint8List> signatureFile(List<int> data) async =>
      ascii.encode('${base64.encode(await sign(data))}\n');
}
