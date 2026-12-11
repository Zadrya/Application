// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/core/domain/time_zone_id.dart';

void main() {
  test('accepts IANA identifiers, aliases included', () {
    for (final zone in [
      'UTC',
      'Europe/Madrid',
      'America/Argentina/Buenos_Aires',
      'Etc/GMT+5',
      'Asia/Calcutta',
      'US/Eastern',
    ]) {
      expect(looksLikeIanaZone(zone), isTrue, reason: zone);
    }
  });

  test('refuses anything else', () {
    for (final zone in [
      '',
      ' ',
      'Europe/',
      '/Madrid',
      'Europe//Madrid',
      'GMT +1',
      '+01:00',
    ]) {
      expect(looksLikeIanaZone(zone), isFalse, reason: zone);
    }
  });
}
