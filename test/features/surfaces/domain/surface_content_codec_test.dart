// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/features/dataset/domain/json_schema.dart';
import 'package:zadrya/features/dataset/domain/strict_json.dart';
import 'package:zadrya/features/surfaces/domain/surface_content.dart';
import 'package:zadrya/features/surfaces/domain/surface_content_codec.dart';

import '../surface_fixtures.dart';

void main() {
  final fixture = surfaceFixture('surface_content_file.json');
  final schema = JsonSchema.fromJson(
    parseStrictJson(
      File('docs/surfaces/surface-content-v1.schema.json').readAsBytesSync(),
    ),
  );

  for (final entry in entriesOf(fixture, 'valid')) {
    test('reads, writes and draws: ${entry['name']} (${entry['source']})', () {
      final bytes = utf8.encode(entry['file']! as String);
      final content = decodeSurfaceContent(bytes);
      expect(fieldsOf(content), entry['expect']);
      expect(utf8.decode(encodeSurfaceContent(content)), entry['file']);
      expect(schema.validate(parseStrictJson(bytes)), isEmpty);
      for (final draw in entriesOf(entry, 'draw')) {
        final drawn = content.visibleAt(DateTime.parse(draw['now']! as String));
        expect(
          drawn,
          draw['shows']! as bool ? content : const NothingActive(),
          reason: '${draw['now']}',
        );
      }
    });
  }

  for (final entry in entriesOf(fixture, 'refused')) {
    test('shows nothing: ${entry['name']} (${entry['source']})', () {
      final bytes = utf8.encode(entry['file']! as String);
      expect(decodeSurfaceContent(bytes), const NothingActive());
    });
  }

  test('bytes that are not UTF-8 show nothing', () {
    expect(decodeSurfaceContent([0x7B, 0xFF, 0x7D]), const NothingActive());
  });

  test('the largest content fits the size a reader accepts', () {
    final content = ActiveWithNames(
      lastTakenAt: DateTime.utc(2026),
      showUntil: DateTime.utc(2027),
      substance: '\u{1F33F}' * maxSurfaceNameLength,
      isEndKnown: true,
      curve: SurfaceCurve(
        startAt: DateTime.utc(2026),
        points: List.filled(surfaceCurvePoints, 100),
        partial: List.generate(surfaceCurvePoints, (i) => i),
        isApproximate: false,
      ),
    );
    final bytes = encodeSurfaceContent(content);
    expect(bytes.length, lessThan(maxSurfaceContentBytes ~/ 4));
    expect(decodeSurfaceContent(bytes), content);
  });
}
