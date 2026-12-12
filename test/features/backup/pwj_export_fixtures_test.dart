// SPDX-License-Identifier: GPL-3.0-or-later

// Keeps the PsychonautWiki Journal export fixtures (test/fixtures/backup/pwj/)
// in the shape docs/pwj-export-format.md describes, so they cannot rot before
// the import mapping reads them. The tables below restate that document.

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const fixtureDir = 'test/fixtures/backup/pwj';

final Map<String, Object?> index = jsonDecode(
  File('$fixtureDir/cases.json').readAsStringSync(),
) as Map<String, Object?>;

/// The kinds of value a field holds.
enum Kind { string, boolean, instant, integer, number, list, object, enumValue }

/// One field of a serialized class: its kind, whether it may be null, whether
/// v11.11 can leave it out (it has a default), the default v11.11 never
/// writes (`encodeDefaults = false`) and, for an enum, its values.
class Field {
  const new(
    this.kind, {
    this.nullable = false,
    this.optional = false,
    this.omitted = Omitted.never,
    this.values = const {},
  });

  final Kind kind;
  final bool nullable;
  final bool optional;
  final Omitted omitted;
  final Set<String> values;
}

/// The default value of a field, which v11.11 leaves out instead of writing.
/// A default of `Instant.now()` is never equal to a stored value: [never].
enum Omitted { never, nullValue, emptyList, falseValue, zero }

bool isOmittedDefault(Omitted omitted, Object? item) => switch (omitted) {
  Omitted.never => false,
  Omitted.nullValue => item == null,
  Omitted.emptyList => item is List && item.isEmpty,
  Omitted.falseValue => item == false,
  Omitted.zero => item == 0,
};

const routes = {
  'ORAL', 'SUBLINGUAL', 'BUCCAL', 'INSUFFLATED', 'RECTAL', 'TRANSDERMAL', //
  'SUBCUTANEOUS', 'INTRAMUSCULAR', 'INTRAVENOUS', 'SMOKED', 'INHALED',
};

const colors = {
  'RED', 'ORANGE', 'YELLOW', 'GREEN', 'MINT', 'TEAL', 'CYAN', 'BLUE', //
  'INDIGO', 'PURPLE', 'PINK', 'BROWN', 'FIRE_ENGINE_RED', 'CORAL', 'TOMATO',
  'CINNABAR', 'RUST', 'ORANGE_RED', 'AUBURN', 'SADDLE_BROWN', 'DARK_ORANGE',
  'DARK_GOLD', 'KHAKI', 'BRONZE', 'GOLD', 'OLIVE', 'OLIVE_DRAB',
  'DARK_OLIVE_GREEN', 'MOSS_GREEN', 'LIME_GREEN', 'LIME', 'FOREST_GREEN',
  'SEA_GREEN', 'JUNGLE_GREEN', 'LIGHT_SEA_GREEN', 'DARK_TURQUOISE',
  'DODGER_BLUE', 'ROYAL_BLUE', 'DEEP_LAVENDER', 'BLUE_VIOLET', 'DARK_VIOLET',
  'HELIOTROPE', 'BYZANTIUM', 'MAGENTA', 'DARK_MAGENTA', 'FUCHSIA',
  'DEEP_PINK', 'GRAYISH_MAGENTA', 'HOT_PINK', 'JAZZBERRY_JAM', 'MAROON',
};

const ratingOptions = {
  'minus', 'plusMinus', 'plus', 'twoPlus', 'threePlus', 'fourPlus', //
};

const stomachFullness = {
  'EMPTY',
  'QUARTERFULL',
  'HALFFULL',
  'FULL',
  'VERYFULL',
};

const classes = <String, Map<String, Field>>{
  'JournalExport': {
    'experiences': Field(Kind.list, optional: true, omitted: Omitted.emptyList),
    'substanceCompanions': Field(
      Kind.list,
      optional: true,
      omitted: Omitted.emptyList,
    ),
    'customSubstances': Field(
      Kind.list,
      optional: true,
      omitted: Omitted.emptyList,
    ),
    'customUnits': Field(Kind.list, optional: true, omitted: Omitted.emptyList),
  },
  'ExperienceSerializable': {
    'title': Field(Kind.string),
    'text': Field(Kind.string),
    'creationDate': Field(Kind.instant, optional: true),
    'sortDate': Field(Kind.instant),
    'isFavorite': Field(
      Kind.boolean,
      optional: true,
      omitted: Omitted.falseValue,
    ),
    'ingestions': Field(Kind.list, optional: true, omitted: Omitted.emptyList),
    'location': Field(
      Kind.object,
      optional: true,
      nullable: true,
      omitted: Omitted.nullValue,
    ),
    'ratings': Field(Kind.list, optional: true, omitted: Omitted.emptyList),
    'timedNotes': Field(Kind.list, optional: true, omitted: Omitted.emptyList),
  },
  'IngestionSerializable': {
    'substanceName': Field(Kind.string),
    'time': Field(Kind.instant),
    'endTime': Field(Kind.instant, nullable: true),
    'creationDate': Field(Kind.instant, optional: true, nullable: true),
    'administrationRoute': Field(Kind.enumValue, values: routes),
    'dose': Field(
      Kind.number,
      optional: true,
      nullable: true,
      omitted: Omitted.nullValue,
    ),
    'isDoseAnEstimate': Field(Kind.boolean),
    'estimatedDoseStandardDeviation': Field(
      Kind.number,
      optional: true,
      nullable: true,
      omitted: Omitted.nullValue,
    ),
    'units': Field(
      Kind.string,
      optional: true,
      nullable: true,
      omitted: Omitted.nullValue,
    ),
    'notes': Field(
      Kind.string,
      optional: true,
      nullable: true,
      omitted: Omitted.nullValue,
    ),
    'stomachFullness': Field(
      Kind.enumValue,
      optional: true,
      nullable: true,
      omitted: Omitted.nullValue,
      values: stomachFullness,
    ),
    'consumerName': Field(
      Kind.string,
      optional: true,
      nullable: true,
      omitted: Omitted.nullValue,
    ),
    'customUnitId': Field(
      Kind.integer,
      optional: true,
      nullable: true,
      omitted: Omitted.nullValue,
    ),
  },
  'RatingSerializable': {
    'option': Field(Kind.enumValue, values: ratingOptions),
    'time': Field(
      Kind.instant,
      optional: true,
      nullable: true,
      omitted: Omitted.nullValue,
    ),
    'creationDate': Field(Kind.instant, optional: true, nullable: true),
  },
  'TimedNoteSerializable': {
    'creationDate': Field(Kind.instant),
    'time': Field(Kind.instant),
    'note': Field(Kind.string),
    'color': Field(Kind.enumValue, values: colors),
    'isPartOfTimeline': Field(Kind.boolean),
  },
  'LocationSerializable': {
    'name': Field(Kind.string),
    'latitude': Field(
      Kind.number,
      optional: true,
      nullable: true,
      omitted: Omitted.nullValue,
    ),
    'longitude': Field(
      Kind.number,
      optional: true,
      nullable: true,
      omitted: Omitted.nullValue,
    ),
  },
  'SubstanceCompanion': {
    'substanceName': Field(Kind.string),
    'color': Field(Kind.enumValue, values: colors),
  },
  'CustomSubstance': {
    'name': Field(Kind.string),
    'units': Field(Kind.string),
    'description': Field(Kind.string),
  },
  'CustomUnitSerializable': {
    'id': Field(Kind.integer, optional: true, omitted: Omitted.zero),
    'substanceName': Field(Kind.string),
    'name': Field(Kind.string),
    'creationDate': Field(Kind.instant, optional: true),
    'administrationRoute': Field(Kind.enumValue, values: routes),
    'dose': Field(
      Kind.number,
      optional: true,
      nullable: true,
      omitted: Omitted.nullValue,
    ),
    'estimatedDoseStandardDeviation': Field(
      Kind.number,
      optional: true,
      nullable: true,
      omitted: Omitted.nullValue,
    ),
    'isEstimate': Field(Kind.boolean),
    'isArchived': Field(Kind.boolean),
    'unit': Field(Kind.string),
    'unitPlural': Field(Kind.string, nullable: true),
    'originalUnit': Field(Kind.string),
    'note': Field(Kind.string),
  },
};

/// Checks [value] against [className] and returns the problems found.
List<String> check(
  Object? value,
  String className,
  String path, {
  required bool unknownKeys,
}) {
  final problems = <String>[];
  if (value is! Map<String, Object?>) return ['$path: not an object'];
  final fields = classes[className]!;
  for (final MapEntry(:key, value: field) in fields.entries) {
    if (!value.containsKey(key)) {
      if (!field.optional) problems.add('$path.$key: missing');
      continue;
    }
    final item = value[key];
    if (isOmittedDefault(field.omitted, item)) {
      problems.add('$path.$key: written at its default');
      continue;
    }
    if (item == null) {
      if (!field.nullable) problems.add('$path.$key: null');
      continue;
    }
    final ok = switch (field.kind) {
      Kind.string => item is String,
      Kind.boolean => item is bool,
      // Room stores whole seconds, so every instant is a multiple of 1000.
      Kind.instant => item is int && item % 1000 == 0,
      Kind.integer => item is int,
      Kind.number => item is num,
      Kind.list => item is List,
      Kind.object => item is Map,
      Kind.enumValue => field.values.contains(item),
    };
    if (!ok) problems.add('$path.$key: unexpected value $item');
  }
  if (!unknownKeys) {
    for (final key in value.keys) {
      if (!fields.containsKey(key)) problems.add('$path.$key: unknown key');
    }
    // v11.11 writes the fields in declaration order.
    final order = [
      for (final key in fields.keys)
        if (value.containsKey(key)) key,
    ];
    if (order.join(',') != value.keys.join(',')) {
      problems.add('$path: keys out of declaration order');
    }
  }
  return problems;
}

List<String> checkList(
  Map<String, Object?> parent,
  String key,
  String className,
  String path, {
  required bool unknownKeys,
}) {
  final items = parent[key] as List<Object?>? ?? const [];
  return [
    for (final (i, item) in items.indexed)
      ...check(item, className, '$path.$key[$i]', unknownKeys: unknownKeys),
  ];
}

/// Whether [text] has white space outside its strings: v11.11 writes compact
/// JSON (no `prettyPrint`), on one line.
bool hasWhitespaceOutsideStrings(String text) {
  var inString = false;
  var escaped = false;
  for (final char in text.split('')) {
    if (inString) {
      if (escaped) {
        escaped = false;
      } else if (char == r'\') {
        escaped = true;
      } else if (char == '"') {
        inString = false;
      }
    } else if (char == '"') {
      inString = true;
    } else if (' \t\n\r'.contains(char)) {
      return true;
    }
  }
  return false;
}

int count(List<Object?> experiences, String key) => experiences.fold(
  0,
  (sum, e) => sum + ((e! as Map<String, Object?>)[key] as List? ?? []).length,
);

void main() {
  final cases = [
    for (final raw in index['cases']! as List<Object?>)
      raw! as Map<String, Object?>,
  ];

  test('cases.json lists every fixture file once', () {
    final listed = [for (final c in cases) c['file']! as String]..sort();
    final present = [
      for (final f in Directory(fixtureDir).listSync())
        if (f.path.endsWith('.json') && !f.path.endsWith('cases.json'))
          f.uri.pathSegments.last,
    ]..sort();
    expect(listed, present);
  });

  for (final c in cases) {
    test('${c['name']} (${c['file']}) has the documented shape', () {
      final text = File('$fixtureDir/${c['file']}').readAsStringSync();
      final unknownKeys = c['unknownKeys']! as bool;
      expect(c['source'], isA<String>());
      // Json.encodeToString writes no trailing newline.
      expect(text.endsWith('\n'), isFalse);
      // A fork may pretty print; v11.11 never does.
      if (!unknownKeys) expect(hasWhitespaceOutsideStrings(text), isFalse);
      final root = jsonDecode(text);
      final problems = check(
        root,
        'JournalExport',
        r'$',
        unknownKeys: unknownKeys,
      );
      expect(problems, isEmpty);
      final journal = root as Map<String, Object?>;
      problems
        ..addAll(
          checkList(
            journal,
            'experiences',
            'ExperienceSerializable',
            r'$',
            unknownKeys: unknownKeys,
          ),
        )
        ..addAll(
          checkList(
            journal,
            'substanceCompanions',
            'SubstanceCompanion',
            r'$',
            unknownKeys: unknownKeys,
          ),
        )
        ..addAll(
          checkList(
            journal,
            'customSubstances',
            'CustomSubstance',
            r'$',
            unknownKeys: unknownKeys,
          ),
        )
        ..addAll(
          checkList(
            journal,
            'customUnits',
            'CustomUnitSerializable',
            r'$',
            unknownKeys: unknownKeys,
          ),
        );
      final experiences = journal['experiences'] as List<Object?>? ?? [];
      for (final (i, raw) in experiences.indexed) {
        final e = raw! as Map<String, Object?>;
        final path = '\$.experiences[$i]';
        problems
          ..addAll(
            checkList(
              e,
              'ingestions',
              'IngestionSerializable',
              path,
              unknownKeys: unknownKeys,
            ),
          )
          ..addAll(
            checkList(
              e,
              'ratings',
              'RatingSerializable',
              path,
              unknownKeys: unknownKeys,
            ),
          )
          ..addAll(
            checkList(
              e,
              'timedNotes',
              'TimedNoteSerializable',
              path,
              unknownKeys: unknownKeys,
            ),
          );
        if (e['location'] != null) {
          problems.addAll(
            check(
              e['location'],
              'LocationSerializable',
              '$path.location',
              unknownKeys: unknownKeys,
            ),
          );
        }
      }
      expect(problems, isEmpty);

      // The export lists experiences by sortDate, oldest first.
      final sortDates = [
        for (final e in experiences)
          (e! as Map<String, Object?>)['sortDate']! as int,
      ];
      expect(sortDates, [...sortDates]..sort());

      final expected = c['expect']! as Map<String, Object?>;
      expect({
        'experiences': experiences.length,
        'ingestions': count(experiences, 'ingestions'),
        'ratings': count(experiences, 'ratings'),
        'timedNotes': count(experiences, 'timedNotes'),
        'substanceCompanions':
            (journal['substanceCompanions'] as List? ?? []).length,
        'customSubstances': (journal['customSubstances'] as List? ?? []).length,
        'customUnits': (journal['customUnits'] as List? ?? []).length,
      }, expected);
    });
  }
}
