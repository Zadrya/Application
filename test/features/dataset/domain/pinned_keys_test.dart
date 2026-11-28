// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/features/dataset/domain/pinned_keys.dart';
import 'package:zadrya/features/dataset/domain/signature.dart';

/// The production keys, pinned byte for byte, so a change to the list is
/// always a reviewed change of this test too.
void main() {
  test('the production list is exactly the key 2026-11', () {
    final keys = productionPinnedKeys;
    expect(keys.map((k) => k.name), ['2026-11']);
    final key = keys.single;
    expect(
      key.raw.map((b) => b.toRadixString(16).padLeft(2, '0')).join(),
      '5013bf9cf158a768356d1f12155521480a9b348e0bc055dc58e1e89fd5215c19',
    );
    expect(key.base64Text, 'UBO/nPFYp2g1bR8SFVUhSAqbNI4LwFXcWOHon9UhXBk=');
  });

  test('every production key is a real Ed25519 key', () {
    for (final key in productionPinnedKeys) {
      expect(key.raw, hasLength(publicKeyLength));
      expect(isSmallOrder(key.raw), isFalse);
    }
  });

  test('the list fits a rotation, with distinct keys and names', () {
    final keys = productionPinnedKeys;
    expect(keys.length, inInclusiveRange(1, maxPinnedKeys));
    expect(keys.map((k) => k.name).toSet(), hasLength(keys.length));
    expect(keys.map((k) => k.base64Text).toSet(), hasLength(keys.length));
  });
}
