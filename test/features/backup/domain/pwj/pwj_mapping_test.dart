// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/features/backup/domain/pwj/pwj_ids.dart';
import 'package:zadrya/features/backup/domain/pwj/pwj_mapping.dart';
import 'package:zadrya/features/backup/domain/pwj/pwj_reader.dart';
import 'package:zadrya/features/journal/domain/models/shulgin_rating.dart';

import 'pwj_cases.dart';

/// The mapping of a PsychonautWiki Journal export into Zadrya's records
/// (docs/adr/0042-pwj-import-mapping.md), against pwj_mapping.json.
void main() {
  final context = pwjCases['context']! as Map<String, Object?>;
  final catalog = _Catalog(
    (context['catalog']! as Map<String, Object?>).map(
      (name, units) => MapEntry(name, (units! as List<Object?>).cast<String>()),
    ),
  );
  final zoneId = context['zoneId']! as String;
  final importedAt = DateTime.parse(context['importedAt']! as String);
  final seed = utf8.encode(context['seed']! as String);

  PwjMappedJournal mapped(Map<String, Object?> c) {
    final reading = readPwjExport(pwjBytesOf(c));
    if (reading is PwjRefused) {
      fail('refused: ${reading.refusal} at ${reading.path}');
    }
    return mapPwjExport(
      (reading as PwjRead).export,
      zoneId: zoneId,
      zoneIsFallback: c['zoneIsFallback'] as bool? ?? false,
      importedAt: importedAt,
      ids: PwjIds(seed),
      catalog: catalog,
    );
  }

  group('every fixture maps with its counts', () {
    for (final c in pwjCasesOf('files')) {
      test('${c['name']} (${c['file']})', () {
        final journal = mapped(c);
        expect(_counts(journal), c['expect']);
      });
    }
  });

  group('rules', () {
    for (final c in pwjCasesOf('rules')) {
      test(c['name']! as String, () {
        final view = _view(mapped(c));
        final expected = c['expect']! as Map<String, Object?>;
        for (final MapEntry(:key, :value) in expected.entries) {
          expect(view[key], value, reason: key);
        }
      });
    }
  });

  test('the same file maps to the same ids, another seed to others', () {
    final c = pwjCasesOf('files')
        .firstWhere((c) => c['file'] == 'concert-night.json');
    final first = mapped(c);
    final again = mapped(c);
    expect(again.experiences, first.experiences);
    expect(again.ingestions, first.ingestions);
    final reading = readPwjExport(pwjBytesOf(c)) as PwjRead;
    final other = mapPwjExport(
      reading.export,
      zoneId: zoneId,
      importedAt: importedAt,
      ids: PwjIds(utf8.encode('another seed')),
      catalog: catalog,
    );
    expect(
      other.experiences.first.experience.id,
      isNot(first.experiences.first.experience.id),
    );
    // Same time prefix: the id's first 48 bits are the record's instant.
    expect(
      other.experiences.first.experience.id.substring(0, 13),
      first.experiences.first.experience.id.substring(0, 13),
    );
  });

  group('ids', () {
    for (final c in pwjCasesOf('mappedIds')) {
      test(c['name']! as String, () {
        final export = (readPwjExport(pwjBytesOf(c)) as PwjRead).export;
        final journal = mapPwjExport(
          export,
          zoneId: zoneId,
          importedAt: importedAt,
          ids: PwjIds.import(),
          catalog: catalog,
        );
        expect({
          'experiences': [for (final r in journal.experiences) r.experience.id],
          'ingestions': [for (final i in journal.ingestions) i.id],
          'ratings': [for (final r in journal.ratings) r.id],
          'timedNotes': [for (final n in journal.timedNotes) n.id],
          'customSubstances': [for (final s in journal.customSubstances) s.id],
          'customUnits': [for (final u in journal.customUnits) u.id],
        }, c['expect']);
      });
    }
  });

  test('a newer export keeps the ids of the records it still has', () {
    for (final file in ['concert-night.json', 'custom-units.json']) {
      final old = jsonDecode(
        File('test/fixtures/backup/pwj/$file').readAsStringSync(),
      ) as Map<String, Object?>;
      final newer = jsonDecode(jsonEncode(old)) as Map<String, Object?>;
      final experiences = newer['experiences']! as List<Object?>;
      final first = experiences.first! as Map<String, Object?>;
      // Edited: a title, a dose and a note; appended: an ingestion, an
      // experience, a custom substance and a custom unit.
      first['title'] = 'Edited title';
      // And, where there are some, a rating's time and a timed note's time.
      if (first['ratings'] case final List<Object?> ratings) {
        final rating = ratings.first! as Map<String, Object?>;
        rating['time'] = (rating['time']! as int) + 600000;
        rating['option'] = 'threePlus';
      }
      if (first['timedNotes'] case final List<Object?> notes) {
        final note = notes.first! as Map<String, Object?>;
        note['time'] = (note['time']! as int) + 600000;
        note['note'] = 'Edited note';
      }
      final ingestions = first['ingestions']! as List<Object?>;
      final ingestion = ingestions.first! as Map<String, Object?>;
      ingestion['dose'] = 123.0;
      ingestion['notes'] = 'Edited';
      ingestions.add({
        ...ingestion,
        'time': (ingestion['time']! as int) + 7200000,
        'creationDate': (ingestion['time']! as int) + 7300000,
      });
      experiences.add({
        ...first,
        'creationDate': 1893456000000,
        'sortDate': 1893456000000,
      });
      ((newer['customSubstances'] ??= <Object?>[]) as List<Object?>).add({
        'name': 'Added',
        'units': 'g',
        'description': '',
      });
      ((newer['customUnits'] ??= <Object?>[]) as List<Object?>).add({
        'id': 99,
        'substanceName': 'MDMA',
        'name': 'Added unit',
        'creationDate': 1893456000000,
        'administrationRoute': 'ORAL',
        'isEstimate': false,
        'isArchived': false,
        'unit': 'pill',
        'unitPlural': null,
        'originalUnit': 'mg',
        'note': '',
      });
      PwjMappedJournal mapOf(Map<String, Object?> json) => mapPwjExport(
        (readPwjExport(utf8.encode(jsonEncode(json))) as PwjRead).export,
        zoneId: zoneId,
        importedAt: importedAt,
        ids: PwjIds.import(),
        catalog: catalog,
      );
      final before = mapOf(old);
      final after = mapOf(newer);
      List<String> idsOf(PwjMappedJournal j) => [
        for (final r in j.experiences) r.experience.id,
        for (final i in j.ingestions) i.id,
        for (final r in j.ratings) r.id,
        for (final n in j.timedNotes) n.id,
        for (final s in j.customSubstances) s.id,
        for (final u in j.customUnits) u.id,
      ];
      final kept = idsOf(after).toSet();
      expect(idsOf(before).where((id) => !kept.contains(id)), isEmpty);
      expect(kept.length, greaterThan(idsOf(before).length), reason: file);
      // The edited ingestion keeps its id.
      expect(
        after.experiences.first.ingestions.first.id,
        before.experiences.first.ingestions.first.id,
      );
      expect(after.experiences.first.ingestions.first.dose, 123.0);
      // The edited rating and note keep theirs, at their new time.
      final ratingsBefore = before.experiences.first.ratings;
      if (ratingsBefore.isNotEmpty) {
        final edited = after.experiences.first.ratings.first;
        expect(edited.id, ratingsBefore.first.id, reason: file);
        expect(edited.at, isNot(ratingsBefore.first.at));
        expect(
          after.experiences.first.ratings,
          hasLength(ratingsBefore.length),
        );
      }
      final notesBefore = before.experiences.first.timedNotes;
      if (notesBefore.isNotEmpty) {
        final edited = after.experiences.first.timedNotes.first;
        expect(edited.id, notesBefore.first.id, reason: file);
        expect(edited.at, isNot(notesBefore.first.at));
        expect(edited.text, 'Edited note');
      }
    }
  });

  test('mapPwjFile maps with the import ids', () {
    final bytes = File('test/fixtures/backup/pwj/concert-night.json')
        .readAsBytesSync();
    final result = mapPwjFile(
      bytes,
      zoneId: zoneId,
      importedAt: importedAt,
      catalog: catalog,
    );
    expect(result, isA<PwjMapped>());
    final journal = (result as PwjMapped).journal;
    final expected = mapPwjExport(
      (readPwjExport(bytes) as PwjRead).export,
      zoneId: zoneId,
      importedAt: importedAt,
      ids: PwjIds.import(),
      catalog: catalog,
    );
    expect(journal.ingestions, expected.ingestions);
    final refused = mapPwjFile(
      utf8.encode('[]'),
      zoneId: zoneId,
      importedAt: importedAt,
      catalog: catalog,
    );
    expect(refused, isA<PwjNotImported>());
    expect(
      (refused as PwjNotImported).refused.refusal,
      PwjRefusal.notPwjExport,
    );
  });

  test('note additions and issues compare by value', () {
    expect(
      const PwjCoordinates(latitude: 1, longitude: 2),
      const PwjCoordinates(latitude: 1, longitude: 2),
    );
    expect(
      const PwjCoordinates(latitude: 1).hashCode,
      const PwjCoordinates(latitude: 1).hashCode,
    );
    expect(const PwjOriginalDose(0, 'mg'), const PwjOriginalDose(0, 'mg'));
    expect(
      const PwjOriginalDose(0, 'mg').hashCode,
      const PwjOriginalDose(0, 'mg').hashCode,
    );
    expect(
      const PwjOriginalDeviation(1, 'mg'),
      const PwjOriginalDeviation(1, 'mg'),
    );
    expect(
      const PwjOriginalDeviation(1, 'mg').hashCode,
      const PwjOriginalDeviation(1, 'mg').hashCode,
    );
    expect(
      const PwjIssue(PwjIssueKind.zeroDose, 'a').hashCode,
      const PwjIssue(PwjIssueKind.zeroDose, 'a').hashCode,
    );
    expect(
      const PwjIssue(PwjIssueKind.zeroDose, 'a'),
      isNot(const PwjIssue(PwjIssueKind.zeroDose, 'b')),
    );
    expect(
      const PwjOverallRating(ShulginOption.plus),
      const PwjOverallRating(ShulginOption.plus),
    );
    expect(
      const PwjOverallRating(ShulginOption.plus).hashCode,
      const PwjOverallRating(ShulginOption.plus).hashCode,
    );
    expect(
      const PwjIssue(PwjIssueKind.zeroDose, 'a').toString(),
      'PwjIssue(zeroDose, a)',
    );
  });
}

final class _Catalog implements PwjCatalog {
  new(this._units);

  final Map<String, List<String>> _units;

  @override
  String? canonicalName(String name) => _units.containsKey(name) ? name : null;

  @override
  Iterable<String> doseUnits(String canonicalName) => _units[canonicalName]!;
}

String _instant(DateTime? at) => at?.toIso8601String() ?? 'null';

Map<String, Object?> _counts(PwjMappedJournal journal) {
  final issues = <String, int>{};
  for (final issue in journal.issues) {
    issues[issue.kind.name] = (issues[issue.kind.name] ?? 0) + 1;
  }
  return {
    'experiences': journal.experiences.length,
    'ingestions': journal.ingestions.length,
    'ratings': journal.ratings.length,
    'overallRatings': journal.noteAdditions.values
        .expand((list) => list)
        .whereType<PwjOverallRating>()
        .length,
    'timedNotes': journal.timedNotes.length,
    'customSubstances': journal.customSubstances.length,
    'customUnits': journal.customUnits.length,
    'customUnitLinks': journal.ingestions
        .where((ingestion) => ingestion.customUnitId != null)
        .length,
    'substanceColors': journal.substanceColors.length,
    'issues': issues,
  };
}

/// The mapped records as JSON values: ids left out, a custom substance ref
/// written `custom:<name>`, a custom unit link as the unit's name.
Map<String, Object?> _view(PwjMappedJournal journal) {
  final customNames = {
    for (final substance in journal.customSubstances)
      substance.id: 'custom:${substance.name}',
  };
  String ref(String value) => customNames[value] ?? value;
  final unitNames = {
    for (final unit in journal.customUnits) unit.id: unit.name,
  };
  final experienceIndex = {
    for (final (i, record) in journal.experiences.indexed)
      record.experience.id: i,
  };
  final ingestionIndex = {
    for (final (i, ingestion) in journal.ingestions.indexed) ingestion.id: i,
  };
  String color(int argb) => argb.toRadixString(16).toUpperCase();
  Object? addition(PwjNoteAddition value) => switch (value) {
    PwjCoordinates(:final latitude, :final longitude) => {
      'coordinates': [latitude, longitude],
    },
    PwjOverallRating(:final option) => {'overallRating': option.name},
    PwjOriginalDose(:final dose, :final units) => {
      'dose': dose,
      'units': units,
    },
    PwjOriginalDeviation(:final deviation, :final units) => {
      'deviation': deviation,
      'units': units,
    },
  };
  return {
    'experiences': [
      for (final e in journal.experiences.map((record) => record.experience))
        {
          'title': e.title,
          'locationText': e.locationText,
          'notes': e.notes,
          'isFavorite': e.isFavorite,
          'createdAt': _instant(e.createdAt),
          'sortAt': _instant(e.sortAt),
        },
    ],
    'ingestions': [
      for (final i in journal.ingestions)
        {
          'experience': experienceIndex[i.experienceId],
          'substanceRef': ref(i.substanceRef),
          'route': i.route.name,
          'dose': i.dose,
          'units': i.units,
          'isEstimate': i.isEstimate,
          'estimateDeviation': i.estimateDeviation,
          'startAt': _instant(i.startAt),
          'endAt': i.endAt == null ? null : _instant(i.endAt),
          'zoneId': i.zoneId,
          'stomach': i.stomach,
          'consumerName': i.consumerName,
          'notes': i.notes,
          'isPlanned': i.isPlanned,
          'customUnit': i.customUnitId == null
              ? null
              : unitNames[i.customUnitId],
        },
    ],
    'consumerNames': [for (final i in journal.ingestions) i.consumerName],
    'ratings': [
      for (final r in journal.ratings)
        {
          'experience': experienceIndex[r.experienceId],
          'at': _instant(r.at),
          'option': r.option.name,
        },
    ],
    'timedNotes': [
      for (final n in journal.timedNotes)
        {
          'experience': experienceIndex[n.experienceId],
          'at': _instant(n.at),
          'text': n.text,
          'color': color(n.colorArgb),
          'showInTimeline': n.showInTimeline,
        },
    ],
    'customSubstances': [
      for (final s in journal.customSubstances)
        {'name': s.name, 'units': s.units, 'description': s.description},
    ],
    'customUnits': [
      for (final u in journal.customUnits)
        {
          'substanceRef': ref(u.substanceRef),
          'name': u.name,
          'unit': u.unit,
          'dosePerUnit': u.dosePerUnit,
          'isEstimate': u.isEstimate,
          'archived': u.archived,
          'createdAt': _instant(u.createdAt),
        },
    ],
    'substanceColors': {
      for (final c in journal.substanceColors)
        ref(c.substanceRef): color(c.colorArgb),
    },
    'noteAdditions': [
      for (final MapEntry(:key, :value) in journal.noteAdditions.entries)
        {
          'experience': ?experienceIndex[key],
          'ingestion': ?ingestionIndex[key],
          'additions': [for (final a in value) addition(a)],
        },
    ],
    'issues': [
      for (final issue in journal.issues) [issue.kind.name, issue.path],
    ],
  };
}
