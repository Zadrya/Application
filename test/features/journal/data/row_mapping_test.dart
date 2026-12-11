// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/features/journal/data/journal_read.dart';
import 'package:zadrya/features/journal/data/row_mapping.dart';
import 'package:zadrya/features/journal/domain/models/custom_substance.dart';
import 'package:zadrya/features/journal/domain/models/custom_unit.dart';
import 'package:zadrya/features/journal/domain/models/experience.dart';
import 'package:zadrya/features/journal/domain/models/ingestion.dart';
import 'package:zadrya/features/journal/domain/models/ingestion_route.dart';
import 'package:zadrya/features/journal/domain/models/shulgin_rating.dart';
import 'package:zadrya/features/journal/domain/models/timed_note.dart';

/// The reference cases (test/fixtures/README.md).
final Map<String, Object?> fixture = jsonDecode(
  File('test/fixtures/journal/row_mapping.json').readAsStringSync(),
) as Map<String, Object?>;

typedef Json = Map<String, Object?>;

double? real(Object? value) => (value as num?)?.toDouble();
DateTime at(Object? millis) => instantOf(millis! as int);

IngestionRow ingestionRow(Json j) => IngestionRow(
  id: j['id']! as String,
  experienceId: j['experienceId']! as String,
  substanceRef: j['substanceRef']! as String,
  route: j['route']! as String,
  dose: real(j['dose']),
  units: j['units']! as String,
  isEstimate: j['isEstimate']! as bool,
  estimateDeviation: real(j['estimateDeviation']),
  startAt: j['startAt']! as int,
  endAt: j['endAt'] as int?,
  tz: j['tz']! as String,
  stomach: j['stomach'] as String?,
  consumerName: j['consumerName'] as String?,
  notes: j['notes']! as String,
  isPlanned: j['isPlanned']! as bool,
  customUnitId: j['customUnitId'] as String?,
);

Ingestion ingestion(Json j) => Ingestion(
  id: j['id']! as String,
  experienceId: j['experienceId']! as String,
  substanceRef: j['substanceRef']! as String,
  route: IngestionRoute.parse(j['route']! as String),
  dose: real(j['dose']),
  units: j['units']! as String,
  isEstimate: j['isEstimate']! as bool,
  estimateDeviation: real(j['estimateDeviation']),
  startAt: at(j['startAt']),
  endAt: j['endAt'] == null ? null : at(j['endAt']),
  zoneId: (j['zoneId'] ?? j['tz'])! as String,
  stomach: j['stomach'] as String?,
  consumerName: j['consumerName'] as String?,
  notes: j['notes']! as String,
  isPlanned: j['isPlanned']! as bool,
  customUnitId: j['customUnitId'] as String?,
);

ExperienceRow experienceRow(Json j) => ExperienceRow(
  id: j['id']! as String,
  title: j['title']! as String,
  locationText: j['locationText']! as String,
  notes: j['notes']! as String,
  isFavorite: j['isFavorite']! as bool,
  createdAt: j['createdAt']! as int,
  sortAt: j['sortAt']! as int,
);

Experience experience(Json j) => Experience(
  id: j['id']! as String,
  title: j['title']! as String,
  locationText: j['locationText']! as String,
  notes: j['notes']! as String,
  isFavorite: j['isFavorite']! as bool,
  createdAt: at(j['createdAt']),
  sortAt: at(j['sortAt']),
);

ShulginRatingRow ratingRow(Json j) => ShulginRatingRow(
  id: j['id']! as String,
  experienceId: j['experienceId']! as String,
  at: j['at']! as int,
  option: j['option']! as String,
);

ShulginRating rating(Json j) => ShulginRating(
  id: j['id']! as String,
  experienceId: j['experienceId']! as String,
  at: at(j['at']),
  option: ShulginOption.parse(j['option']! as String)!,
);

TimedNoteRow noteRow(Json j) => TimedNoteRow(
  id: j['id']! as String,
  experienceId: j['experienceId']! as String,
  at: j['at']! as int,
  noteText: j['text']! as String,
  colorArgb: j['colorArgb']! as int,
  showInTimeline: j['showInTimeline']! as bool,
);

TimedNote note(Json j) => TimedNote(
  id: j['id']! as String,
  experienceId: j['experienceId']! as String,
  at: at(j['at']),
  text: j['text']! as String,
  colorArgb: j['colorArgb']! as int,
  showInTimeline: j['showInTimeline']! as bool,
);

CustomSubstanceRow substanceRow(Json j) => CustomSubstanceRow(
  id: j['id']! as String,
  name: j['name']! as String,
  units: j['units']! as String,
  description: j['description']! as String,
);

CustomSubstance substance(Json j) => CustomSubstance(
  id: j['id']! as String,
  name: j['name']! as String,
  units: j['units']! as String,
  description: j['description']! as String,
);

CustomUnitRow unitRow(Json j) => CustomUnitRow(
  id: j['id']! as String,
  substanceRef: j['substanceRef']! as String,
  name: j['name']! as String,
  unit: j['unit']! as String,
  dosePerUnit: real(j['dosePerUnit']),
  isEstimate: j['isEstimate']! as bool,
  archived: j['archived']! as bool,
  createdAt: j['createdAt']! as int,
);

CustomUnit unit(Json j) => CustomUnit(
  id: j['id']! as String,
  substanceRef: j['substanceRef']! as String,
  name: j['name']! as String,
  unit: j['unit']! as String,
  dosePerUnit: real(j['dosePerUnit']),
  isEstimate: j['isEstimate']! as bool,
  archived: j['archived']! as bool,
  createdAt: at(j['createdAt']),
);

String kindOf(ReadProblem problem) => switch (problem) {
  SkippedRow() => 'skipped',
  ZoneReadAsUtc() => 'zoneReadAsUtc',
  DeviationDropped() => 'deviationDropped',
};

/// Runs the cases of one table: [read] maps the row built by [row], and the
/// expected value is built by [value] from the row with the case's changes.
void referenceCases<R, T>(
  String section,
  JournalTable table,
  R Function(Json) row,
  MappedRow<T> Function(R) read,
  T Function(Json) value,
) {
  final data = fixture[section]! as Json;
  final base = data['base']! as Json;
  for (final raw in data['cases']! as List<Object?>) {
    final entry = raw! as Json;
    final stored = {...base, ...entry['change']! as Json};
    final expected = entry['expect']! as Json;
    test('${entry['name']} (${entry['source']})', () {
      final mapped = read(row(stored));
      if (expected['skipped'] case final String reason) {
        expect(mapped.value, isNull);
        expect(mapped.problems, [
          SkippedRow(
            table,
            stored['id']! as String,
            SkipReason.values.byName(reason),
          ),
        ]);
      } else {
        expect(mapped.value, value({...stored, ...expected['read']! as Json}));
        expect(
          mapped.problems.map(kindOf),
          (expected['problems'] as List<Object?>?) ?? isEmpty,
        );
        for (final problem in mapped.problems) {
          expect((problem.table, problem.rowId), (table, stored['id']));
        }
      }
    });
  }
}

void main() {
  group('ingestion rows', () {
    referenceCases(
      'ingestion',
      JournalTable.ingestion,
      ingestionRow,
      ingestionFromRow,
      ingestion,
    );

    test('a zone read as UTC keeps the stored zone in the problem', () {
      final base = (fixture['ingestion']! as Json)['base']! as Json;
      final mapped = ingestionFromRow(ingestionRow({...base, 'tz': '+01:00'}));
      expect(
        mapped.problems.single,
        ZoneReadAsUtc(base['id']! as String, '+01:00'),
      );
    });
  });

  group('experience rows', () {
    referenceCases(
      'experience',
      JournalTable.experience,
      experienceRow,
      experienceFromRow,
      experience,
    );
  });

  group('rating rows', () {
    referenceCases(
      'shulginRating',
      JournalTable.shulginRating,
      ratingRow,
      ratingFromRow,
      rating,
    );
  });

  group('timed note rows', () {
    referenceCases(
      'timedNote',
      JournalTable.timedNote,
      noteRow,
      timedNoteFromRow,
      note,
    );
  });

  group('custom substance rows', () {
    referenceCases(
      'customSubstance',
      JournalTable.customSubstance,
      substanceRow,
      customSubstanceFromRow,
      substance,
    );
  });

  group('custom unit rows', () {
    referenceCases(
      'customUnit',
      JournalTable.customUnit,
      unitRow,
      customUnitFromRow,
      unit,
    );
  });

  group('JournalRead', () {
    test('gathers values and problems in order, unmodifiable', () {
      const skipped = SkippedRow(
        JournalTable.ingestion,
        'a',
        SkipReason.blankRoute,
      );
      const dropped = DeviationDropped('b');
      final read = gather([
        const MappedRow<int>(1),
        const MappedRow<int>(null, [skipped]),
        const MappedRow<int>(2, [dropped]),
      ]);
      expect(read.items, [1, 2]);
      expect(read.problems, [skipped, dropped]);
      expect(read.isComplete, isFalse);
      expect(JournalRead<int>(const [1]).isComplete, isTrue);
      expect(() => read.items.add(3), throwsUnsupportedError);
      expect(read.problems.clear, throwsUnsupportedError);
    });

    test('problems are equal by value and name no free text', () {
      expect(
        const SkippedRow(JournalTable.timedNote, 'a', SkipReason.invalidValue),
        const SkippedRow(JournalTable.timedNote, 'a', SkipReason.invalidValue),
      );
      expect(
        const SkippedRow(
          JournalTable.timedNote,
          'a',
          SkipReason.invalidValue,
        ).hashCode,
        const SkippedRow(
          JournalTable.timedNote,
          'a',
          SkipReason.invalidValue,
        ).hashCode,
      );
      expect(
        const SkippedRow(JournalTable.timedNote, 'a', SkipReason.invalidValue),
        isNot(
          const SkippedRow(JournalTable.timedNote, 'a', SkipReason.blankRoute),
        ),
      );
      expect(const DeviationDropped('a'), const DeviationDropped('a'));
      expect(
        const DeviationDropped('a').hashCode,
        const DeviationDropped('a').hashCode,
      );
      expect(
        const ZoneReadAsUtc('a', 'x').hashCode,
        const ZoneReadAsUtc('a', 'x').hashCode,
      );
      expect(
        const ZoneReadAsUtc('a', 'x'),
        isNot(const ZoneReadAsUtc('a', 'y')),
      );
      expect(
        const SkippedRow(
          JournalTable.ingestion,
          'a',
          SkipReason.blankRoute,
        ).toString(),
        'SkippedRow(ingestion, a, blankRoute)',
      );
      expect(const ZoneReadAsUtc('a', 'secret').toString(), 'ZoneReadAsUtc(a)');
      expect(const DeviationDropped('a').toString(), 'DeviationDropped(a)');
    });
  });
}
