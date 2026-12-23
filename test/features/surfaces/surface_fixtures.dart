// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:zadrya/features/surfaces/domain/surface_content.dart';

/// Reads a reference case file of test/fixtures/surfaces/.
Map<String, Object?> surfaceFixture(String name) =>
    jsonDecode(File('test/fixtures/surfaces/$name').readAsStringSync())
        as Map<String, Object?>;

/// The list [key] of [fixture].
List<Map<String, Object?>> entriesOf(
  Map<String, Object?> fixture,
  String key,
) => (fixture[key]! as List<Object?>).cast<Map<String, Object?>>();

/// Every field of [content] as the fixtures write them, instants in ISO
/// 8601; a field the content does not have is absent.
Map<String, Object?> fieldsOf(SurfaceContent content) => switch (content) {
  NothingActive() => {'state': 'none'},
  ActiveWithoutNames() => {'state': 'active', ..._times(content)},
  ActiveWithNames(:final curve) => {
    'state': 'activeNamed',
    ..._times(content),
    'substance': content.substance,
    'isEndKnown': content.isEndKnown,
    if (curve != null)
      'curve': {
        'startAt': curve.startAt.toIso8601String(),
        'isApproximate': curve.isApproximate,
        'points': curve.points,
        'partial': curve.partial,
      },
  },
};

Map<String, Object?> _times(ActiveContent content) => {
  'lastTakenAt': content.lastTakenAt.toIso8601String(),
  'showUntil': content.showUntil.toIso8601String(),
};
