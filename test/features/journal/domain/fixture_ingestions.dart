// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:zadrya/features/journal/domain/models/ingestion.dart';
import 'package:zadrya/features/journal/domain/models/ingestion_route.dart';

/// Reads a reference case file of test/fixtures/journal/.
Map<String, Object?> journalFixture(String name) =>
    jsonDecode(File('test/fixtures/journal/$name').readAsStringSync())
        as Map<String, Object?>;

/// The UUIDv7 a short fixture identifier stands for: `e<n>` an experience,
/// `i<n>` an ingestion, `c<n>` a custom unit, with one digit for n.
String uuid(String short) {
  assert(
    RegExp(r'^[eic][0-9]$').hasMatch(short),
    'not a short fixture identifier: $short',
  );
  return switch (short[0]) {
    'e' => '019ad2a0-0000-7000-8000-0000000000e${short.substring(1)}',
    'c' => '019ad2a0-0000-7000-8000-0000000000c${short.substring(1)}',
    _ => '019ad2a0-0000-7000-8000-00000000000${short.substring(1)}',
  };
}

/// An ingestion from a fixture entry, its missing fields from [defaults].
Ingestion ingestionFrom(
  Map<String, Object?> defaults,
  Map<String, Object?> entry, {
  String id = 'i1',
  String experience = 'e1',
}) {
  final json = {...defaults, ...entry};
  final customUnit = json['customUnitId'] as String?;
  final end = json['endAt'] as String?;
  return Ingestion(
    id: uuid(json['id'] as String? ?? id),
    experienceId: uuid(json['experience'] as String? ?? experience),
    substanceRef: json['substanceRef']! as String,
    route: IngestionRoute.parse(json['route']! as String),
    dose: (json['dose'] as num?)?.toDouble(),
    units: json['units']! as String,
    isEstimate: json['isEstimate']! as bool,
    startAt: DateTime.parse(json['startAt']! as String),
    endAt: end == null ? null : DateTime.parse(end),
    zoneId: json['zoneId']! as String,
    consumerName: json['consumerName'] as String?,
    isPlanned: json['isPlanned']! as bool,
    customUnitId: customUnit == null ? null : uuid(customUnit),
  );
}

/// The cases of one section of a fixture.
Iterable<Map<String, Object?>> casesOf(
  Map<String, Object?> fixture,
  String section,
) => ((fixture[section]! as Map<String, Object?>)['cases']! as List<Object?>)
    .cast<Map<String, Object?>>();
