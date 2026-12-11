// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:zadrya/features/dataset/domain/models/substance_dataset.dart';
import 'package:zadrya/features/dataset/domain/semantic_version.dart';
import 'package:zadrya/features/substances/domain/interactions/interaction_index.dart';

/// Reads a reference case file of test/fixtures/substances/interactions/.
Map<String, Object?> readFixture(String name) => jsonDecode(
  File('test/fixtures/substances/interactions/$name').readAsStringSync(),
) as Map<String, Object?>;

/// The raw JSON of the bundled dataset.
final Map<String, Object?> bundledJson = jsonDecode(
  File('assets/dataset/substances.json').readAsStringSync(),
) as Map<String, Object?>;

/// The bundled dataset.
final SubstanceDataset bundled = SubstanceDataset.fromJson(bundledJson);

/// The custom substance named 'My blend' in the matrix cases.
const customBlend = '019ad2a0-0000-7000-8000-0000000000c2';

/// A target written as `substance:<name>`, `group:<id>` or `other:<name>`.
InteractionTarget targetOf(String text) {
  final colon = text.indexOf(':');
  final value = text.substring(colon + 1);
  return switch (text.substring(0, colon)) {
    'substance' => SubstanceTarget(value),
    'group' => GroupTarget(value),
    _ => OtherTarget(value),
  };
}

/// The fixture notation of [target].
String targetText(InteractionTarget target) => switch (target) {
  SubstanceTarget(:final name) => 'substance:$name',
  GroupTarget(:final groupId) => 'group:$groupId',
  OtherTarget(:final name) => 'other:$name',
};

/// A dataset with the [substances] of a synthetic fixture (name to its
/// interaction lists, classes and routes, each under its route name) and
/// its [groups].
SubstanceDataset syntheticDataset(
  Map<String, Object?> substances, {
  Map<String, Object?> groups = const {},
}) {
  List<String> strings(Object? list) => [
    for (final item in list as List<Object?>? ?? const []) item! as String,
  ];
  List<InteractionTarget> targets(Object? list) => [
    for (final text in strings(list)) targetOf(text),
  ];
  return SubstanceDataset(
    schemaVersion: SemanticVersion.parse('1.0.0'),
    datasetVersion: SemanticVersion.parse('1.0.0'),
    attribution: const [],
    categories: const [],
    interactionGroups: [
      for (final MapEntry(:key, :value) in groups.entries)
        SubstanceGroup(id: key, name: key, members: strings(value)),
    ],
    crossToleranceGroups: const [],
    substances: [
      for (final MapEntry(:key, :value) in substances.entries)
        _substance(key, value! as Map<String, Object?>, strings, targets),
    ],
  );
}

Substance _substance(
  String name,
  Map<String, Object?> json,
  List<String> Function(Object?) strings,
  List<InteractionTarget> Function(Object?) targets,
) {
  return Substance(
    name: name,
    aliases: strings(json['aliases']),
    url: 'https://example.org/$name',
    categories: const [],
    classes: SubstanceClasses(
      psychoactive: strings(json['psychoactive']),
      chemical: strings(json['chemical']),
    ),
    roas: [
      for (final MapEntry(:key, :value) in json.entries)
        if (value is Map<String, Object?> &&
            AdministrationRoute.values.any((r) => r.name == key))
          Roa(
            route: AdministrationRoute.values.byName(key),
            duration: value.isEmpty ? null : PhaseDurations.fromJson(value),
          ),
    ],
    crossTolerances: const [],
    interactions: Interactions(
      dangerous: targets(json['dangerous']),
      unsafe: targets(json['unsafe']),
      uncertain: targets(json['uncertain']),
    ),
    toxicities: const [],
  );
}

/// The levels by name.
InteractionLevel levelOf(Object? name) =>
    InteractionLevel.values.byName(name! as String);
