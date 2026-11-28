// SPDX-License-Identifier: GPL-3.0-or-later

/// Readers for the parsed JSON of a dataset, used by the models' `fromJson`.
///
/// Documents are validated against the schema before they are read, so a
/// failure here means the models and the schema disagree: it throws a
/// [FormatException] that names the key.
library;

/// The JSON object [value], or a [FormatException] naming [what].
Map<String, Object?> objectOf(Object? value, String what) =>
    value is Map<String, Object?>
    ? value
    : throw FormatException('$what is not a JSON object');

/// The required text at [key].
String requiredString(Map<String, Object?> json, String key) {
  final value = json[key];
  return value is String
      ? value
      : throw FormatException('"$key" is missing or not text');
}

/// The optional text at [key].
String? optionalString(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value == null && !json.containsKey(key)) return null;
  return value is String ? value : throw FormatException('"$key" is not text');
}

/// The optional number at [key], kept as the int or double it was.
num? optionalNumber(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value == null && !json.containsKey(key)) return null;
  return value is num ? value : throw FormatException('"$key" is not a number');
}

/// The required array at [key], each item read by [read], as an
/// unmodifiable list.
List<T> requiredList<T>(
  Map<String, Object?> json,
  String key,
  T Function(Object? item) read,
) {
  final value = json[key];
  if (value is! List<Object?>) {
    throw FormatException('"$key" is missing or not an array');
  }
  return List.unmodifiable(value.map(read));
}

/// The optional array at [key], or null when absent.
List<T>? optionalList<T>(
  Map<String, Object?> json,
  String key,
  T Function(Object? item) read,
) => json.containsKey(key) ? requiredList(json, key, read) : null;

/// An array item that must be text.
String stringItem(Object? item) =>
    item is String ? item : throw const FormatException('an item is not text');

/// The optional object at [key], read by [read].
T? optionalObject<T>(
  Map<String, Object?> json,
  String key,
  T Function(Map<String, Object?> json) read,
) {
  if (!json.containsKey(key)) return null;
  return read(objectOf(json[key], '"$key"'));
}

/// Adds [key] to [json] when [value] is not null.
void putIfPresent(Map<String, Object?> json, String key, Object? value) {
  if (value != null) json[key] = value;
}
