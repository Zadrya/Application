// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:meta/meta.dart';
import 'package:zadrya/features/dataset/domain/models/json_reading.dart';

/// One source of the dataset, with the license of that source (not of the
/// dataset). The app shows the list; it is inside the signed bytes.
@immutable
final class Attribution {
  /// Creates an attribution.
  const new({required this.name, required this.url, required this.license});

  /// Reads an attribution from its JSON object.
  factory fromJson(Object? json) {
    final map = objectOf(json, 'an attribution');
    return Attribution(
      name: requiredString(map, 'name'),
      url: requiredString(map, 'url'),
      license: requiredString(map, 'license'),
    );
  }

  /// Name of the source.
  final String name;

  /// Address of the source, https only.
  final String url;

  /// License of the source, an SPDX identifier where one exists.
  final String license;

  /// The JSON object of this attribution.
  Map<String, Object?> toJson() => {
    'name': name,
    'url': url,
    'license': license,
  };

  @override
  bool operator ==(Object other) =>
      other is Attribution &&
      other.name == name &&
      other.url == url &&
      other.license == license;

  @override
  int get hashCode => Object.hash(name, url, license);
}
