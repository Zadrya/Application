// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/core/database/uuid_v7.dart';
import 'package:zadrya/core/domain/uuid_v7_text.dart';

void main() {
  test('accepts what the generator writes', () {
    expect(isUuidV7(UuidV7().next()), isTrue);
  });

  test('refuses anything else', () {
    for (final id in [
      '',
      // Version 4, a wrong variant, upper case, a line end, no hyphens.
      '0197a3c2-1b4d-4e5f-8a6b-0c1d2e3f4a5b',
      '0197a3c2-1b4d-7e5f-ca6b-0c1d2e3f4a5b',
      '0197A3C2-1B4D-7E5F-8A6B-0C1D2E3F4A5B',
      '0197a3c2-1b4d-7e5f-8a6b-0c1d2e3f4a5b\n',
      '0197a3c21b4d7e5f8a6b0c1d2e3f4a5b',
    ]) {
      expect(isUuidV7(id), isFalse, reason: id);
    }
  });
}
