// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:cryptography/dart.dart';
import 'package:flutter_test/flutter_test.dart';

/// The files copied from Zadrya/Data, pinned by SHA-256 (assets/dataset/README.md).
/// A change to any of them must come with a reviewed change of this list.
const _pinned = {
  'assets/dataset/substances.json':
      '73434e22b39b44e217c70d45c8c9e7ae005e2fd062c5259e918daafac86907a6',
  'assets/dataset/schema/substances.schema.json':
      '7be13aae8230a32b354aad3ad6e474e65cabd2d5afabdc01f69c62390f40c327',
  'assets/dataset/schema/manifest.schema.json':
      'bbe2d84dff88d270c707e110143a84fb746e630c3c90ca7cef4013cb0ec0cac4',
};

String _sha256Hex(List<int> bytes) => const DartSha256()
    .hashSync(bytes)
    .bytes
    .map((b) => b.toRadixString(16).padLeft(2, '0'))
    .join();

void main() {
  for (final MapEntry(key: path, value: sha256) in _pinned.entries) {
    test('$path is the pinned copy from Zadrya/Data', () {
      expect(_sha256Hex(File(path).readAsBytesSync()), sha256);
    });
  }
}
