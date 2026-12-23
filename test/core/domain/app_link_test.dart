// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/core/domain/app_link.dart';

const _id = '0197a3c2-1b4d-7e5f-8a6b-0c1d2e3f4a5b';

/// The text of a link against app_links.json, and what its values show when
/// printed (docs/adr/0056-deep-links.md).
void main() {
  final fixture = jsonDecode(
    File('test/fixtures/links/app_links.json').readAsStringSync(),
  ) as Map<String, Object?>;

  group('the text of a link', () {
    for (final c
        in (fixture['cases']! as List<Object?>).cast<Map<String, Object?>>()) {
      test('${c['name']}', () {
        final text = c['text']! as String;
        final expected = c['expect'] as Map<String, Object?>?;
        final link = AppLink.tryParse(text);

        expect(link, switch (expected?['place']) {
          null => isNull,
          'logIngestion' => const LogIngestionLink(),
          'experience' => ExperienceLink(expected!['id']! as String),
          final place => throw StateError('unknown place $place'),
        });
        if (link != null) expect(link.text, text);
      });
    }
  });

  test('a link is equal to one to the same place only', () {
    expect(ExperienceLink(_id), ExperienceLink(_id));
    expect(ExperienceLink(_id).hashCode, ExperienceLink(_id).hashCode);
    expect(
      ExperienceLink(_id),
      isNot(ExperienceLink(_id.replaceFirst('0197', '0198'))),
    );
    expect(ExperienceLink(_id), isNot(const LogIngestionLink()));
  });

  test('a bad id is refused, and neither the error nor a link prints it', () {
    expect(
      () => ExperienceLink('Night at home'),
      throwsA(
        isArgumentError.having(
          (error) => error.toString(),
          'text',
          isNot(contains('Night')),
        ),
      ),
    );
    expect(ExperienceLink(_id).toString(), isNot(contains(_id)));
  });
}
