// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:zadrya/features/dataset/domain/signature.dart';

/// The public keys that downloaded dataset releases must be signed with
/// (docs/SPEC.md, "Substance dataset": two keys, so they can be rotated).
///
/// EMPTY ON PURPOSE. The owner generates the key pair and has not sent the
/// public key yet, so no key is pinned and every download is refused with
/// `NoPinnedKeysException`: the app fails closed. To pin a key, add
/// `PinnedKey.fromBase64('<name>', '<base64>')` with the name of its file in
/// Zadrya/Data `keys/` and the value of `PinnedKey.base64` there, in a
/// reviewed pull request (docs/adr/0011-dataset-loading.md).
///
/// A getter, not a constant, because [PinnedKey] checks every key when it is
/// made: a key of the wrong length or a point of small order fails at once.
List<PinnedKey> get productionPinnedKeys => const [];
