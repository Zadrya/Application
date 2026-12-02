// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:meta/meta.dart';
import 'package:zadrya/features/dataset/domain/models/substance_dataset.dart';
import 'package:zadrya/features/journal/domain/models/checks.dart';

/// The route of administration of an ingestion: one the dataset names, or a
/// custom one the user typed (schema v1 stores both as text in
/// `ingestion.route`).
@immutable
sealed class IngestionRoute {
  const new();

  /// The route stored as [name]: the dataset route of that name, or else a
  /// custom route. Throws an [ArgumentError] when [name] is blank, or names
  /// a dataset route in another case or with spaces around it ("Oral",
  /// " oral "); the data mapper trims and lowercases those first (ADR 0014).
  factory parse(String name) {
    for (final route in AdministrationRoute.values) {
      if (route.name == name) return DatasetRoute(route);
    }
    return CustomRoute(name);
  }

  /// The name stored in the database.
  String get name;
}

/// A route the dataset names, with its doses and durations.
final class DatasetRoute extends IngestionRoute {
  /// Creates the route.
  const new(this.route);

  /// The dataset route.
  final AdministrationRoute route;

  @override
  String get name => route.name;

  @override
  bool operator ==(Object other) =>
      other is DatasetRoute && other.route == route;

  @override
  int get hashCode => route.hashCode;
}

/// A route the dataset does not name; no dose range, curve or interaction
/// window comes from the dataset for it.
final class CustomRoute extends IngestionRoute {
  /// Creates the route. [name] must not be blank, nor the name of a dataset
  /// route once trimmed and lowercased ("Oral", " oral "): a stored name
  /// always parses back to the same route, and a dataset route is never
  /// hidden behind a custom one without doses or durations.
  new(this.name) {
    checkNotBlank(name, 'route');
    final folded = name.trim().toLowerCase();
    if (AdministrationRoute.values.any((route) => route.name == folded)) {
      throw ArgumentError.value(name, 'route', 'a dataset route');
    }
  }

  @override
  final String name;

  @override
  bool operator ==(Object other) => other is CustomRoute && other.name == name;

  @override
  int get hashCode => name.hashCode;
}
