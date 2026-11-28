// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:meta/meta.dart';

/// A version of the form MAJOR.MINOR.PATCH, as the dataset schemas define it:
/// ASCII digits without leading zeros, and no pre-release or build part.
///
/// Versions compare as numbers, component by component (`1.10.0` is higher
/// than `1.9.0`), never as text (Zadrya/Data ADR 3).
@immutable
final class SemanticVersion implements Comparable<SemanticVersion> {
  /// Creates a version from its components, which must not be negative.
  const new(this.major, this.minor, this.patch)
    : assert(major >= 0 && minor >= 0 && patch >= 0, 'negative component');

  /// Reads [text], or throws a [FormatException].
  factory parse(String text) =>
      tryParse(text) ??
      (throw FormatException('not a MAJOR.MINOR.PATCH version', text));

  /// Reads [text], or returns null.
  static SemanticVersion? tryParse(String text) {
    final match = _pattern.firstMatch(text);
    if (match == null) return null;
    final parts = [for (var i = 1; i <= 3; i++) _component(match.group(i)!)];
    if (parts.contains(null)) return null;
    return SemanticVersion(parts[0]!, parts[1]!, parts[2]!);
  }

  // The "semver" pattern of the schemas. Dart's `$` without the multiline
  // flag matches only at the very end, so no trailing line feed passes.
  static final _pattern = RegExp(
    r'^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$',
  );

  // Above 2^53 - 1 a component is not exact in a JSON number or on the web.
  static const _maxComponent = 9007199254740991;

  static int? _component(String digits) {
    if (digits.length > 16) return null;
    final value = int.parse(digits);
    return value > _maxComponent ? null : value;
  }

  /// The major version: a change here breaks readers of the previous one.
  final int major;

  /// The minor version: additive changes.
  final int minor;

  /// The patch version.
  final int patch;

  @override
  int compareTo(SemanticVersion other) {
    if (major != other.major) return major.compareTo(other.major);
    if (minor != other.minor) return minor.compareTo(other.minor);
    return patch.compareTo(other.patch);
  }

  /// Whether this version is lower than [other].
  bool operator <(SemanticVersion other) => compareTo(other) < 0;

  /// Whether this version is lower than or equal to [other].
  bool operator <=(SemanticVersion other) => compareTo(other) <= 0;

  /// Whether this version is higher than [other].
  bool operator >(SemanticVersion other) => compareTo(other) > 0;

  /// Whether this version is higher than or equal to [other].
  bool operator >=(SemanticVersion other) => compareTo(other) >= 0;

  @override
  bool operator ==(Object other) =>
      other is SemanticVersion && compareTo(other) == 0;

  @override
  int get hashCode => Object.hash(major, minor, patch);

  @override
  String toString() => '$major.$minor.$patch';
}
