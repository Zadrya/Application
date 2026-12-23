// SPDX-License-Identifier: GPL-3.0-or-later

/// The file the native surfaces read, version 1
/// (docs/surfaces/surface-content-v1.schema.json,
/// docs/adr/0053-content-of-surfaces-outside-the-app.md).
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:zadrya/features/dataset/domain/strict_json.dart';
import 'package:zadrya/features/surfaces/domain/surface_content.dart';

/// The version this app writes, and the only one it reads.
const surfaceContentVersion = 1;

/// The largest file a reader accepts, in bytes; every valid content is
/// smaller.
const maxSurfaceContentBytes = 4096;

/// [content] as the bytes of its file: compact UTF-8 JSON, instants as
/// integer milliseconds since the Unix epoch. Fields a content does not have
/// are absent, never empty or null.
Uint8List encodeSurfaceContent(SurfaceContent content) => utf8.encode(
  jsonEncode({
    'version': surfaceContentVersion,
    ...switch (content) {
      NothingActive() => {'state': 'none'},
      ActiveWithoutNames() => {'state': 'active', ..._times(content)},
      ActiveWithNames(:final substance, :final isEndKnown, :final curve) => {
        'state': 'activeNamed',
        ..._times(content),
        'substance': substance,
        'isEndKnown': isEndKnown,
        if (curve != null)
          'curve': {
            'startAt': curve.startAt.millisecondsSinceEpoch,
            'isApproximate': curve.isApproximate,
            'points': curve.points,
            'partial': curve.partial,
          },
      },
    },
  }),
);

Map<String, Object> _times(ActiveContent content) => {
  'lastTakenAt': content.lastTakenAt.millisecondsSinceEpoch,
  'showUntil': content.showUntil.millisecondsSinceEpoch,
};

/// The content of a file's [bytes]. Another version, an unknown or missing
/// field, a value out of range, or anything that is not strict JSON reads as
/// [NothingActive]: a surface never shows a part of a damaged file.
SurfaceContent decodeSurfaceContent(List<int> bytes) {
  if (bytes.length > maxSurfaceContentBytes) return const NothingActive();
  try {
    return _content(parseStrictJson(bytes)) ?? const NothingActive();
  } on StrictJsonException {
    return const NothingActive();
    // The content types refuse with an ArgumentError by contract, and
    // DateTime does for an instant out of its range.
    // ignore: avoid_catching_errors
  } on ArgumentError {
    return const NothingActive();
  }
}

SurfaceContent? _content(Object? json) {
  if (json is! Map<String, Object?>) return null;
  // 1.0 is a double here, and equal to 1: only an integer is a version.
  if (json['version'] case final version
      when version is! int || version != surfaceContentVersion) {
    return null;
  }
  switch (json) {
    case {
          'state': 'active',
          'lastTakenAt': final int lastTakenAt,
          'showUntil': final int showUntil,
        }
        when json.length == 4:
      return ActiveWithoutNames(
        lastTakenAt: _instant(lastTakenAt),
        showUntil: _instant(showUntil),
      );
    case {
          'state': 'activeNamed',
          'lastTakenAt': final int lastTakenAt,
          'showUntil': final int showUntil,
          'substance': final String substance,
          'isEndKnown': final bool isEndKnown,
        }
        when json.length == (json.containsKey('curve') ? 7 : 6):
      final curve = json.containsKey('curve') ? _curve(json['curve']) : null;
      if (curve == null && json.containsKey('curve')) return null;
      return ActiveWithNames(
        lastTakenAt: _instant(lastTakenAt),
        showUntil: _instant(showUntil),
        substance: substance,
        isEndKnown: isEndKnown,
        curve: curve,
      );
  }
  return null;
}

SurfaceCurve? _curve(Object? json) => switch (json) {
  {
    'startAt': final int startAt,
    'isApproximate': final bool isApproximate,
    'points': final List<Object?> points,
    'partial': final List<Object?> partial,
  }
      when json.length == 4 &&
          points.every((p) => p is int?) &&
          partial.every((p) => p is int) =>
    SurfaceCurve(
      startAt: _instant(startAt),
      isApproximate: isApproximate,
      points: points.cast<int?>(),
      partial: partial.cast<int>(),
    ),
  _ => null,
};

DateTime _instant(int millis) =>
    DateTime.fromMillisecondsSinceEpoch(millis, isUtc: true);
