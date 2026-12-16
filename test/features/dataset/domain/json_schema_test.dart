// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:collection';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/features/dataset/domain/json_schema.dart';
import 'package:zadrya/features/dataset/domain/strict_json.dart';

/// Reference cases: the schema fixtures of Zadrya/Data
/// (test/fixtures/dataset/README.md), with the verdicts of the pipeline.
void main() {
  const fixtures = 'test/fixtures/dataset/schema';
  final expected = jsonDecode(
    File('$fixtures/invalid-cases.json').readAsStringSync(),
  ) as Map<String, Object?>;

  Object? read(File file) => parseStrictJson(file.readAsBytesSync());

  JsonSchema schemaOf(String name) => JsonSchema.fromJson(
    read(File('assets/dataset/schema/$name.schema.json')),
  );

  List<File> filesIn(String directory) =>
      Directory(directory).listSync().whereType<File>().toList()
        ..sort((a, b) => a.path.compareTo(b.path));

  String nameOf(File file) =>
      file.uri.pathSegments.last.replaceFirst(RegExp(r'\.json$'), '');

  for (final name in ['substances', 'manifest']) {
    group('$name schema', () {
      final schema = schemaOf(name);
      final cases = expected[name]! as Map<String, Object?>;

      for (final file in filesIn('$fixtures/$name/valid')) {
        test('accepts valid/${nameOf(file)}', () {
          expect(schema.validate(read(file)), isEmpty);
        });
      }

      final invalid = filesIn('$fixtures/$name/invalid');
      test('has a verdict for every invalid document', () {
        expect(invalid.map(nameOf).toSet(), cases.keys.toSet());
      });

      for (final file in invalid) {
        final verdict = cases[nameOf(file)]! as Map<String, Object?>;
        test('rejects invalid/${nameOf(file)} with ${verdict['rule']}', () {
          final found = schema.validate(read(file));
          expect(found.map((v) => (v.path, v.keyword)).toSet(), {
            (verdict['path'], verdict['rule']),
          }, reason: found.join('\n'));
          expect(schema.isValid(read(file)), isFalse);
        });
      }
    });
  }

  test('the manifest schema refuses date-year-zero, as the pipeline does', () {
    final manifest =
        read(File('$fixtures/manifest/valid/release.json'))!
            as Map<String, Object?>;
    final found = schemaOf('manifest')
        .validate({...manifest, 'date': '0000-01-01'});
    expect(found.map((v) => (v.path, v.keyword)), [(r'$.date', 'format')]);
  });

  group('refuses schemas it cannot apply in full', () {
    Map<String, Object?> schema(Map<String, Object?> rules) => {
      r'$schema': 'https://json-schema.org/draft/2020-12/schema',
      ...rules,
    };

    final unsupported = {
      'another dialect': {
        r'$schema': 'http://json-schema.org/draft-07/schema#',
      },
      'a schema that is not an object': <String, Object?>{},
      'an unknown keyword': schema({'minLength': 1}),
      'a nested unknown keyword': schema({
        'properties': {
          'a': {'uniqueItems': true},
        },
      }),
      'a remote reference': schema({r'$ref': 'https://example.org/s.json'}),
      'a reference to a missing definition': schema({r'$ref': r'#/$defs/x'}),
      'a reference outside the definitions': schema({r'$ref': '#/properties'}),
      'an unknown format': schema({'format': 'email'}),
      'an unknown type': schema({'type': 'decimal'}),
      'an empty type list': schema({'type': <Object?>[]}),
      'an invalid pattern': schema({'pattern': '('}),
      'a pattern that is not a string': schema({'pattern': 1}),
      'an empty oneOf': schema({'oneOf': <Object?>[]}),
      'a oneOf that is not a list': schema({'oneOf': <String, Object?>{}}),
      'a properties value that is not an object': schema({'properties': 1}),
      'a required list of numbers': schema({
        'required': [1],
      }),
      'a dependentRequired list of numbers': schema({
        'dependentRequired': {
          'a': [1],
        },
      }),
      'a minimum that is not a number': schema({'minimum': '1'}),
      'a negative minItems': schema({'minItems': -1}),
      'an enum that is not a list': schema({'enum': 'a'}),
      'a subschema that is a number': schema({'not': 1}),
    };
    for (final MapEntry(key: name, value: document) in unsupported.entries) {
      test(name, () {
        expect(
          () => JsonSchema.fromJson(
            name == 'a schema that is not an object' ? 1 : document,
          ),
          throwsA(isA<UnsupportedSchemaException>()),
        );
      });
    }

    test('with the place in the schema', () {
      expect(
        () => JsonSchema.fromJson(schema({'minLength': 1})),
        throwsA(
          isA<UnsupportedSchemaException>().having(
            (e) => '$e',
            'text',
            'UnsupportedSchemaException: the keyword "minLength" at #/minLength',
          ),
        ),
      );
    });
  });

  group('keywords', () {
    JsonSchema of(Map<String, Object?> rules) => JsonSchema.fromJson({
      r'$schema': 'https://json-schema.org/draft/2020-12/schema',
      ...rules,
    });

    test('true and false schemas', () {
      final schema = of({
        'properties': {'yes': true, 'no': false},
        'additionalProperties': {'type': 'string'},
      });
      expect(schema.isValid({'yes': 1, 'other': 'x'}), isTrue);
      expect(schema.validate({'no': 1}).single.keyword, 'false');
      expect(schema.validate({'other': 1}).single.path, r'$.other');
    });

    test('type lists, integer and null', () {
      final schema = of({
        'type': ['integer', 'null'],
      });
      expect(schema.isValid(1), isTrue);
      expect(schema.isValid(1.0), isTrue);
      expect(schema.isValid(null), isTrue);
      expect(schema.isValid(1.5), isFalse);
      expect(schema.isValid(1e300), isTrue, reason: 'a large double');
      expect(schema.isValid(-0.0), isTrue);
      expect(of({'type': 'boolean'}).isValid(true), isTrue);
      expect(of({'type': 'boolean'}).isValid(0), isFalse);
    });

    test('const and enum compare JSON values', () {
      expect(of({'const': 1}).isValid(1.0), isTrue);
      expect(of({'const': 1}).isValid(true), isFalse);
      expect(
        of({
          'const': {
            'a': [1, 'x'],
          },
        }).isValid({
          'a': [1.0, 'x'],
        }),
        isTrue,
      );
      expect(
        of({
          'const': {'a': 1},
        }).isValid({'a': 1, 'b': 2}),
        isFalse,
      );
      expect(
        of({
          'const': {'a': 1},
        }).isValid({'b': 1}),
        isFalse,
      );
      expect(
        of({
          'const': [1],
        }).isValid([1, 2]),
        isFalse,
      );
      expect(
        of({
          'const': [1],
        }).isValid([2]),
        isFalse,
      );
      expect(
        of({
          'enum': ['a', 'b'],
        }).validate('c').single.keyword,
        'enum',
      );
    });

    test('a oneOf with more than one match', () {
      final schema = of({
        'oneOf': [
          {'type': 'string'},
          {'type': 'string'},
        ],
      });
      expect(schema.validate('x').single.keyword, 'oneOf');
    });

    test('members that are not identifiers in paths', () {
      final schema = of({
        'additionalProperties': {'type': 'string'},
      });
      expect(schema.validate({'a b': 1}).single.path, r"$['a b']");
    });

    test('dates are real calendar days', () {
      final schema = of({'format': 'date'});
      expect(schema.isValid('2024-02-29'), isTrue);
      expect(schema.isValid('2023-02-29'), isFalse);
      expect(schema.isValid('2023-13-01'), isFalse);
      expect(schema.isValid('2023-00-01'), isFalse);
      expect(schema.isValid('2023-01-00'), isFalse);
      expect(schema.isValid('2023-1-01'), isFalse);
      expect(schema.isValid('0001-01-01'), isTrue);
      expect(schema.isValid('0000-01-01'), isFalse, reason: 'date-year-zero');
      expect(schema.isValid(7), isTrue, reason: 'format applies to strings');
    });

    test('long values are shortened in messages', () {
      final violation = of({'type': 'number'}).validate('x' * 100).single;
      expect(violation.message.length, lessThan(100));
      expect(violation.toString(), startsWith(r'$: "xxx'));
      expect(violation, SchemaViolation(r'$', 'type', violation.message));
      expect(
        violation.hashCode,
        SchemaViolation(r'$', 'type', violation.message).hashCode,
      );
    });
  });

  group('a limit', () {
    final numbers = JsonSchema.fromJson({
      r'$schema': 'https://json-schema.org/draft/2020-12/schema',
      'items': {'type': 'string'},
    });

    test('stops at the first violations in document order', () {
      final found = numbers.validate(List.filled(1000, 0), limit: 3);
      expect([for (final v in found) v.path], [r'$[0]', r'$[1]', r'$[2]']);
      expect(numbers.validate(List.filled(1000, 0)), hasLength(1000));
    });

    test('stops reading the document', () {
      final items = _CountingList(1000);
      numbers.validate(items, limit: 3);
      expect(items.read, 3);
      items.read = 0;
      expect(numbers.isValid(items), isFalse);
      expect(items.read, 1);
    });

    test('changes nothing below it, and is positive', () {
      expect(numbers.validate(['a', 1], limit: 2).single.path, r'$[1]');
      expect(numbers.validate(['a'], limit: 1), isEmpty);
      expect(() => numbers.validate(1, limit: 0), throwsArgumentError);
    });
  });

  group('whole doubles become integers', () {
    final schema = JsonSchema.fromJson({
      r'$schema': 'https://json-schema.org/draft/2020-12/schema',
      r'$defs': {
        'instant': {
          'type': ['integer', 'null'],
        },
      },
      'properties': {
        'at': {r'$ref': r'#/$defs/instant'},
        'list': {
          'items': {'type': 'integer'},
        },
        'dose': {'type': 'number'},
        'either': {
          'type': ['integer', 'number'],
        },
        'free': {'type': 'object'},
      },
      'additionalProperties': {'type': 'integer'},
    });

    test('only where the schema says integer', () {
      final read = schema.withIntegers({
        'at': 1e3,
        'list': [1.0, 2, -0.0],
        'dose': 10.0,
        'either': 10.0,
        'free': {'x': 1.0},
        'other': 5.0,
      });
      // As text, since 1 == 1.0 in Dart.
      expect(
        '$read',
        '{at: 1000, list: [1, 2, 0], dose: 10.0, either: 10.0, '
            'free: {x: 1.0}, other: 5}',
      );
      expect('${schema.withIntegers({'at': null})}', '{at: null}');
    });

    test('only when exact: 2^53 - 1 is, 2^53 is not', () {
      expect(
        '${schema.withIntegers({'at': 9007199254740991.0})}',
        '{at: 9007199254740991}',
      );
      for (final beyond in [9007199254740992.0, -9007199254740992.0, 1e300]) {
        expect(() => schema.withIntegers({'at': beyond}), throwsArgumentError);
      }
      expect(wholeNumber(1.5), isNull);
      expect(wholeNumber(double.infinity), isNull);
      expect(wholeNumber(double.nan), isNull);
    });
  });
}

/// A list of numbers that counts how many were read.
final class _CountingList extends ListBase<Object?> {
  new(this.length);

  @override
  int length;

  int read = 0;

  @override
  Object? operator [](int index) {
    read++;
    return 0;
  }

  @override
  void operator []=(int index, Object? value) => throw UnsupportedError('');
}
