// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:zadrya/features/dataset/domain/signature.dart';

/// The public keys that downloaded dataset releases must be signed with
/// (docs/SPEC.md, "Substance dataset": up to two keys, so they can be
/// rotated). A release is accepted only if one of them verifies its exact
/// bytes; any other signature is refused (docs/adr/0011-dataset-loading.md).
///
/// Each key is the standard base64 of its 32 raw bytes, named after its file
/// in Zadrya/Data `keys/`, whose `PinnedKey.base64` gives the same value:
/// - `2026-11`: `keys/2026-11.pem`, the owner's first signing key.
///
/// To rotate, add the next key here in a reviewed pull request, ship that
/// app, sign with the new key, and later remove the old one (Zadrya/Data
/// `keys/README.md`).
///
/// A getter, not a constant, because [PinnedKey] checks every key when it is
/// made: a key of the wrong length or a point of small order fails at once.
List<PinnedKey> get productionPinnedKeys => [
  PinnedKey.fromBase64(
    '2026-11',
    'UBO/nPFYp2g1bR8SFVUhSAqbNI4LwFXcWOHon9UhXBk=',
  ),
];
