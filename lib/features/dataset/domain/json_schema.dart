// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:meta/meta.dart';
import 'package:zadrya/features/dataset/domain/strict_json.dart';

/// A schema uses something this validator does not implement. The schema is
/// refused as a whole, so nothing is ever validated by half a schema.
final class UnsupportedSchemaException implements Exception {
  /// Creates the exception for what was found at [path] of the schema.
  const new(this.message, this.path);

  /// What is not supported.
  final String message;

  /// Where in the schema, as a JSON pointer.
  final String path;

  @override
  String toString() => 'UnsupportedSchemaException: $message at $path';
}

/// One place where a document breaks its schema.
@immutable
final class SchemaViolation {
  /// Creates a violation of [keyword] at [path] of the document.
  const new(this.path, this.keyword, this.message);

  /// Where in the document, such as `$.substances[3].name`.
  final String path;

  /// The schema keyword that failed, such as `pattern`.
  final String keyword;

  /// What is wrong, in English, for logs and tests.
  final String message;

  @override
  bool operator ==(Object other) =>
      other is SchemaViolation &&
      other.path == path &&
      other.keyword == keyword &&
      other.message == message;

  @override
  int get hashCode => Object.hash(path, keyword, message);

  @override
  String toString() => '$path: $message ($keyword)';
}

/// A validator of JSON Schema draft 2020-12 for exactly the keywords that the
/// Zadrya/Data schemas may use.
///
/// Zadrya/Data restricts its schemas to a fixed keyword list and fails its
/// own tests on any other (`schema/README.md` there, "For contributors"):
/// `$ref`, `additionalProperties`, `const`, `enum`, `format`, `items`,
/// `maximum`, `minItems`, `minProperties`, `minimum`, `not`, `oneOf`,
/// `pattern`, `type`, `required` and `dependentRequired`, with `properties`
/// and `$defs` for structure. This class implements those, with the same
/// meaning as the `jsonschema` package the pipeline uses (format assertions
/// on), and refuses a schema with any other keyword, a `$ref` outside the
/// document or an unknown `format` ([UnsupportedSchemaException]): it fails
/// closed instead of ignoring a rule. Patterns run as ECMA 262 regular
/// expressions in Unicode mode; the schemas write them for both dialects.
///
/// There is no maintained pure Dart validator without networking (the
/// `json_schema` package fetches remote references over HTTP), hence this one
/// (docs/adr/0011-dataset-loading.md).
final class JsonSchema {
  new _(this._root) {
    _check(_root, '#');
  }

  /// Compiles [document], the parsed JSON of a schema, or throws
  /// [UnsupportedSchemaException].
  factory fromJson(Object? document) {
    if (document is! Map<String, Object?>) {
      throw const UnsupportedSchemaException('a schema is an object', '#');
    }
    final dialect = document[r'$schema'];
    if (dialect != 'https://json-schema.org/draft/2020-12/schema') {
      throw UnsupportedSchemaException('dialect $dialect', r'#/$schema');
    }
    return JsonSchema._(document);
  }

  final Map<String, Object?> _root;
  final _patterns = <String, RegExp>{};

  static const _annotations = {
    r'$schema',
    r'$id',
    r'$comment',
    'title',
    'description',
  };

  static const _keywords = {
    r'$ref',
    r'$defs',
    'additionalProperties',
    'const',
    'dependentRequired',
    'enum',
    'format',
    'items',
    'maximum',
    'minItems',
    'minProperties',
    'minimum',
    'not',
    'oneOf',
    'pattern',
    'properties',
    'required',
    'type',
  };

  static const _types = {
    'object',
    'array',
    'string',
    'number',
    'integer',
    'boolean',
    'null',
  };

  static const _formats = {'date'};

  /// Returns every violation of the schema in [document], ordered by path.
  /// An empty list means valid.
  ///
  /// With a [limit], validation stops at that many violations, the first in
  /// document order, and returns those: a file that is not trusted may hold
  /// millions. The branches of a `oneOf` are still judged in full, because
  /// the branch the document meant depends on all their failures, so a
  /// schema for such files should not use `oneOf`.
  List<SchemaViolation> validate(Object? document, {int? limit}) {
    if (limit != null && limit < 1) {
      throw ArgumentError.value(limit, 'limit', 'must be positive');
    }
    return _violations(_root, document, r'$', limit: limit)..sort((a, b) {
      final byPath = a.path.compareTo(b.path);
      return byPath != 0 ? byPath : a.keyword.compareTo(b.keyword);
    });
  }

  /// Whether [document] is valid.
  bool isValid(Object? document) => validate(document, limit: 1).isEmpty;

  /// A copy of [document], which must be valid, with an `int` for every whole
  /// `double` where this schema says `integer`: JSON Schema counts `1.0` and
  /// `1e3` as integers, and Dart reads them as doubles. Values the schema
  /// calls `number`, or says nothing about, stay as they are. A `oneOf` is
  /// not followed.
  ///
  /// Throws an [ArgumentError], without the value, for a whole double beyond
  /// ±(2^53 - 1), which may not be the number that was written.
  Object? withIntegers(Object? document) => _withIntegers(_root, document);

  Object? _withIntegers(Object? schema, Object? value) {
    if (schema is! Map<String, Object?>) return value;
    final ref = schema[r'$ref'];
    final resolved = ref == null
        ? value
        : _withIntegers(_resolve(ref, '#'), value);
    switch (resolved) {
      case final double number:
        final type = schema['type'];
        final names = type is List<Object?> ? type : [type];
        if (!names.contains('integer') || names.contains('number')) {
          return number;
        }
        return wholeNumber(number) ??
            (throw ArgumentError('an integer a double cannot hold exactly'));
      case final List<Object?> list when schema.containsKey('items'):
        final items = schema['items'];
        return [for (final item in list) _withIntegers(items, item)];
      case final Map<String, Object?> map:
        final properties = schema['properties'];
        final known = properties is Map<String, Object?>
            ? properties
            : const <String, Object?>{};
        final additional = schema['additionalProperties'];
        if (known.isEmpty && additional == null) return map;
        return <String, Object?>{
          for (final MapEntry(:key, :value) in map.entries)
            key: _withIntegers(
              known.containsKey(key) ? known[key] : additional,
              value,
            ),
        };
      default:
        return resolved;
    }
  }

  // ---- compile time: refuse what is not implemented

  void _check(Object? schema, String at) {
    if (schema is bool) return;
    if (schema is! Map<String, Object?>) {
      throw UnsupportedSchemaException('a schema is an object or a bool', at);
    }
    for (final MapEntry(:key, :value) in schema.entries) {
      final here = '$at/$key';
      if (_annotations.contains(key)) continue;
      if (!_keywords.contains(key)) {
        throw UnsupportedSchemaException('the keyword "$key"', here);
      }
      switch (key) {
        case r'$defs':
        case 'properties':
          for (final entry in _map(value, here).entries) {
            _check(entry.value, '$here/${entry.key}');
          }
        case 'additionalProperties':
        case 'items':
        case 'not':
          _check(value, here);
        case 'oneOf':
          final branches = _list(value, here);
          if (branches.isEmpty) {
            throw UnsupportedSchemaException('an empty oneOf', here);
          }
          for (var i = 0; i < branches.length; i++) {
            _check(branches[i], '$here/$i');
          }
        case r'$ref':
          _resolve(value, here);
        case 'type':
          final names = value is List<Object?> ? value : [value];
          if (names.isEmpty || names.any((t) => !_types.contains(t))) {
            throw UnsupportedSchemaException('the type $value', here);
          }
        case 'format':
          if (!_formats.contains(value)) {
            throw UnsupportedSchemaException('the format $value', here);
          }
        case 'pattern':
          if (value is! String) {
            throw UnsupportedSchemaException('a pattern is a string', here);
          }
          _pattern(value, here);
        case 'required':
          if (_list(value, here).any((e) => e is! String)) {
            throw UnsupportedSchemaException('required lists strings', here);
          }
        case 'dependentRequired':
          for (final entry in _map(value, here).entries) {
            final names = _list(entry.value, '$here/${entry.key}');
            if (names.any((e) => e is! String)) {
              throw UnsupportedSchemaException('lists of strings', here);
            }
          }
        case 'minimum':
        case 'maximum':
          if (value is! num) {
            throw UnsupportedSchemaException('a number', here);
          }
        case 'minItems':
        case 'minProperties':
          if (value is! int || value < 0) {
            throw UnsupportedSchemaException('a count', here);
          }
        case 'enum':
          _list(value, here);
      }
    }
  }

  Map<String, Object?> _map(Object? value, String at) =>
      value is Map<String, Object?>
      ? value
      : throw UnsupportedSchemaException('an object', at);

  List<Object?> _list(Object? value, String at) => value is List<Object?>
      ? value
      : throw UnsupportedSchemaException('an array', at);

  /// Only references into `$defs` of this document: nothing is ever fetched.
  Object? _resolve(Object? ref, String at) {
    final match = ref is String ? _localRef.firstMatch(ref) : null;
    final defs = _root[r'$defs'];
    if (match == null || defs is! Map<String, Object?>) {
      throw UnsupportedSchemaException('the reference $ref', at);
    }
    final name = match.group(1)!;
    if (!defs.containsKey(name)) {
      throw UnsupportedSchemaException('the missing definition $name', at);
    }
    return defs[name];
  }

  static final _localRef = RegExp(r'^#/\$defs/([A-Za-z0-9_]+)$');

  RegExp _pattern(String source, String at) =>
      _patterns.putIfAbsent(source, () {
        try {
          return RegExp(source, unicode: true);
        } on FormatException {
          throw UnsupportedSchemaException('the pattern $source', at);
        }
      });

  // ---- validation

  void _validate(Object? schema, Object? value, String path, _Found found) {
    if (schema == true) return;
    if (schema == false) {
      found.add(SchemaViolation(path, 'false', 'no value is allowed here'));
      return;
    }
    final rules = schema! as Map<String, Object?>;

    void fail(String keyword, String message) =>
        found.add(SchemaViolation(path, keyword, message));

    final ref = rules[r'$ref'];
    if (ref != null) _validate(_resolve(ref, path), value, path, found);

    final type = rules['type'];
    if (type != null) {
      final names = type is List<Object?> ? type : [type];
      if (!names.any((name) => _hasType(value, name! as String))) {
        fail('type', '${_describe(value)} is not of type $type');
      }
    }

    if (rules.containsKey('const') && !_jsonEquals(value, rules['const'])) {
      fail('const', '${_describe(value)} is not ${rules['const']}');
    }

    final allowed = rules['enum'];
    if (allowed is List<Object?> &&
        !allowed.any((option) => _jsonEquals(value, option))) {
      fail('enum', '${_describe(value)} is not one of $allowed');
    }

    if (value is num) {
      final minimum = rules['minimum'];
      if (minimum is num && value < minimum) {
        fail('minimum', '$value is less than the minimum of $minimum');
      }
      final maximum = rules['maximum'];
      if (maximum is num && value > maximum) {
        fail('maximum', '$value is greater than the maximum of $maximum');
      }
    }

    if (value is String) {
      final pattern = rules['pattern'];
      if (pattern is String && !_pattern(pattern, path).hasMatch(value)) {
        fail('pattern', '${_describe(value)} does not match $pattern');
      }
      if (rules['format'] == 'date' && !_isDate(value)) {
        fail('format', '${_describe(value)} is not a date');
      }
    }

    if (value is List<Object?>) {
      final minItems = rules['minItems'];
      if (minItems is int && value.length < minItems) {
        fail('minItems', 'fewer than $minItems items');
      }
      final items = rules['items'];
      if (items != null) {
        for (var i = 0; i < value.length; i++) {
          _validate(items, value[i], '$path[$i]', found);
        }
      }
    }

    if (value is Map<String, Object?>) {
      _validateObject(rules, value, path, found, fail);
    }

    final oneOf = rules['oneOf'];
    if (oneOf is List<Object?>) _validateOneOf(oneOf, value, path, found);

    if (rules.containsKey('not') &&
        _violations(rules['not'], value, path, limit: 1).isEmpty) {
      fail('not', '${_describe(value)} must not match');
    }
  }

  List<SchemaViolation> _violations(
    Object? schema,
    Object? value,
    String path, {
    int? limit,
  }) {
    final found = _Found(limit);
    try {
      _validate(schema, value, path, found);
    } on _LimitReached {
      // The caller asked for no more.
    }
    return found.violations;
  }

  /// Like the pipeline (`_expand` in `zadrya_data.schema`): when no branch
  /// matches and exactly one branch has no failed `const`, the document meant
  /// that branch (they differ by `kind`), and its failures are reported.
  void _validateOneOf(
    List<Object?> branches,
    Object? value,
    String path,
    _Found found,
  ) {
    final failures = [
      for (final branch in branches) _violations(branch, value, path),
    ];
    final matching = failures.where((inner) => inner.isEmpty).length;
    if (matching == 1) return;
    final chosen = failures
        .where((inner) => !inner.any((v) => v.keyword == 'const'))
        .toList();
    if (matching == 0 && chosen.length == 1) {
      chosen.single.forEach(found.add);
    } else {
      found.add(
        SchemaViolation(
          path,
          'oneOf',
          'matches $matching of the oneOf schemas, not exactly 1',
        ),
      );
    }
  }

  void _validateObject(
    Map<String, Object?> rules,
    Map<String, Object?> value,
    String path,
    _Found found,
    void Function(String keyword, String message) fail,
  ) {
    final required = rules['required'];
    if (required is List<Object?>) {
      for (final name in required) {
        if (!value.containsKey(name)) fail('required', '"$name" is required');
      }
    }
    final minProperties = rules['minProperties'];
    if (minProperties is int && value.length < minProperties) {
      fail('minProperties', 'fewer than $minProperties properties');
    }
    final dependent = rules['dependentRequired'];
    if (dependent is Map<String, Object?>) {
      for (final MapEntry(:key, value: names) in dependent.entries) {
        if (!value.containsKey(key)) continue;
        for (final name in names! as List<Object?>) {
          if (!value.containsKey(name)) {
            fail('dependentRequired', '"$name" is required when "$key" is');
          }
        }
      }
    }
    final properties = rules['properties'] is Map<String, Object?>
        ? rules['properties']! as Map<String, Object?>
        : const <String, Object?>{};
    final additional = rules['additionalProperties'];
    for (final MapEntry(:key, value: property) in value.entries) {
      final here = '$path${_member(key)}';
      if (properties.containsKey(key)) {
        _validate(properties[key], property, here, found);
      } else if (additional != null) {
        if (additional == false) {
          found.add(
            SchemaViolation(
              path,
              'additionalProperties',
              '"$key" is not allowed',
            ),
          );
        } else {
          _validate(additional, property, here, found);
        }
      }
    }
  }

  static final _identifier = RegExp(r'^[A-Za-z_][A-Za-z0-9_]*$');

  static String _member(String key) =>
      _identifier.hasMatch(key) ? '.$key' : "['$key']";

  static bool _hasType(Object? value, String name) => switch (name) {
    'object' => value is Map<String, Object?>,
    'array' => value is List<Object?>,
    'string' => value is String,
    'number' => value is num,
    // As Python's float.is_integer(): any finite double without a fraction,
    // however large.
    'integer' =>
      value is int || (value is double && value.isFinite && value % 1 == 0),
    'boolean' => value is bool,
    'null' => value == null,
    _ => false,
  };

  /// JSON equality: numbers by value (1 equals 1.0), never a bool as a number.
  static bool _jsonEquals(Object? a, Object? b) {
    if (a is num && b is num) return a == b;
    if (a is List<Object?> && b is List<Object?>) {
      if (a.length != b.length) return false;
      for (var i = 0; i < a.length; i++) {
        if (!_jsonEquals(a[i], b[i])) return false;
      }
      return true;
    }
    if (a is Map<String, Object?> && b is Map<String, Object?>) {
      if (a.length != b.length) return false;
      for (final MapEntry(:key, :value) in a.entries) {
        if (!b.containsKey(key) || !_jsonEquals(value, b[key])) return false;
      }
      return true;
    }
    return a == b;
  }

  static final _date = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$');

  /// An RFC 3339 full-date that is a real calendar day.
  static bool _isDate(String text) {
    final match = _date.firstMatch(text);
    if (match == null) return false;
    final year = int.parse(match.group(1)!);
    final month = int.parse(match.group(2)!);
    final day = int.parse(match.group(3)!);
    // RFC 3339 and Python's date have no year 0, so 0000 is refused.
    if (year < 1 || month < 1 || month > 12 || day < 1) return false;
    final date = DateTime.utc(year, month, day);
    return date.month == month && date.day == day;
  }

  static String _describe(Object? value) {
    final text = value is String ? '"$value"' : '$value';
    return text.length <= 60 ? text : '${text.substring(0, 57)}...';
  }
}

/// [value] as an `int` when it is whole and within ±(2^53 - 1), where every
/// integer is exactly one double; null otherwise.
int? wholeNumber(num value) =>
    value % 1 == 0 && value.abs() <= maxSafeInteger ? value.toInt() : null;

/// The violations found so far. [add] stops the validation, by throwing
/// [_LimitReached], at the [limit].
final class _Found {
  new(this.limit);

  final int? limit;
  final violations = <SchemaViolation>[];

  void add(SchemaViolation violation) {
    violations.add(violation);
    if (violations.length == limit) throw const _LimitReached();
  }
}

final class _LimitReached implements Exception {
  const new();
}
