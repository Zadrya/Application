// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/features/backup/domain/export_document.dart';
import 'package:zadrya/features/backup/domain/export_document_codec.dart';
import 'package:zadrya/features/backup/domain/import_format.dart';
import 'package:zadrya/features/backup/domain/import_plan.dart';
import 'package:zadrya/features/backup/domain/incoming_journal.dart';
import 'package:zadrya/features/backup/domain/plan_import.dart';
import 'package:zadrya/features/backup/domain/pwj/pwj_mapping.dart';
import 'package:zadrya/features/journal/domain/experience_grouping.dart';
import 'package:zadrya/features/journal/domain/models/checks.dart';
import 'package:zadrya/features/journal/domain/models/custom_substance.dart';
import 'package:zadrya/features/journal/domain/models/custom_unit.dart';
import 'package:zadrya/features/journal/domain/models/experience.dart';
import 'package:zadrya/features/journal/domain/models/ingestion.dart';
import 'package:zadrya/features/journal/domain/models/ingestion_route.dart';
import 'package:zadrya/features/journal/domain/models/shulgin_rating.dart';
import 'package:zadrya/features/journal/domain/models/timed_note.dart';

typedef _Json = Map<String, Object?>;

final _cases = jsonDecode(
  File('test/fixtures/backup/merge_cases.json').readAsStringSync(),
) as _Json;

List<_Json> _list(_Json json, String key) =>
    ((json[key] ?? const <Object?>[]) as List<Object?>).cast<_Json>();

const _kinds = 'eirnsum';

/// "i12" as a UUIDv7.
String _id(String short) {
  final kind = _kinds.indexOf(short[0]);
  if (kind < 0) throw ArgumentError.value(short, 'short');
  final number = short.substring(1).padLeft(12, '0');
  return '01900000-0000-7000-800$kind-$number';
}

final _short = RegExp(r'^01900000-0000-7000-800([0-6])-0*([0-9]+)$');
final _shortRef = RegExp(r'^s[0-9]+$');

String _ref(String ref) => _shortRef.hasMatch(ref) ? _id(ref) : ref;

final _start = DateTime.utc(2026, 5, 1, 20);

DateTime _at(Object? minutes, [Object? ms]) => _start.add(
  Duration(minutes: (minutes ?? 0) as int, milliseconds: (ms ?? 0) as int),
);

int _minutes(DateTime at) => at.difference(_start).inMinutes;

ExportedExperience _experience(_Json json) {
  final id = _id(json['id']! as String);
  final ingestions = [
    for (final i in _list(json, 'ingestions'))
      Ingestion(
        id: _id(i['id']! as String),
        experienceId: id,
        substanceRef: _ref((i['substance'] ?? 'LSD') as String),
        route: IngestionRoute.parse((i['route'] ?? 'oral') as String),
        dose: i.containsKey('dose') ? (i['dose'] as num?)?.toDouble() : 100,
        units: (i['units'] ?? 'µg') as String,
        startAt: _at(i['at'], i['ms']),
        endAt: i['end'] == null ? null : _at(i['end']),
        isEstimate: (i['estimate'] ?? false) as bool,
        estimateDeviation: (i['deviation'] as num?)?.toDouble(),
        stomach: i['stomach'] as String?,
        zoneId: (i['zone'] ?? 'Europe/Madrid') as String,
        consumerName: i['who'] as String?,
        notes: (i['notes'] ?? '') as String,
        isPlanned: (i['planned'] ?? false) as bool,
        customUnitId: i['unit'] == null ? null : _id(i['unit']! as String),
      ),
  ];
  return ExportedExperience(
    Experience(
      id: id,
      createdAt: _at(json['createdAt']),
      sortAt: experienceSortAt(ingestions) ?? _at(json['sortAt']),
      title: (json['title'] ?? '') as String,
      locationText: (json['place'] ?? '') as String,
      isFavorite: (json['favorite'] ?? false) as bool,
      notes: (json['text'] ?? '') as String,
    ),
    ingestions: ingestions,
    ratings: [
      for (final r in _list(json, 'ratings'))
        ShulginRating(
          id: _id(r['id']! as String),
          experienceId: id,
          at: _at(r['at']),
          option: ShulginOption.parse(r['option']! as String)!,
        ),
    ],
    timedNotes: [
      for (final n in _list(json, 'notes'))
        TimedNote(
          id: _id(n['id']! as String),
          experienceId: id,
          at: _at(n['at']),
          text: n['text']! as String,
          colorArgb: (n['color'] ?? 0) as int,
          showInTimeline: (n['timeline'] ?? true) as bool,
        ),
    ],
  );
}

/// [json] as a journal; [filled] is the creation date, in minutes, of the
/// units without one, as the PsychonautWiki Journal mapping fills it.
ExportDocument _document(_Json json, [int filled = 0]) => ExportDocument(
  exportedAt: _start,
  appVersion: '1.0.0',
  datasetVersion: '1.0.0',
  experiences: _list(json, 'experiences').map(_experience),
  customSubstances: [
    for (final s in _list(json, 'customSubstances'))
      CustomSubstance(
        id: _id(s['id']! as String),
        name: s['name']! as String,
        units: s['units']! as String,
        description: (s['description'] ?? '') as String,
      ),
  ],
  customUnits: [
    for (final u in _list(json, 'customUnits'))
      CustomUnit(
        id: _id(u['id']! as String),
        substanceRef: _ref((u['substance'] ?? 'MDMA') as String),
        name: (u['name'] ?? 'pill') as String,
        unit: (u['unit'] ?? 'pill') as String,
        dosePerUnit: (u['perUnit'] as num?)?.toDouble(),
        isEstimate: (u['isEstimate'] ?? false) as bool,
        archived: (u['archived'] ?? false) as bool,
        createdAt: _at(u['createdAt'] ?? filled),
      ),
  ],
  substanceColors: [
    for (final c in (json['colors'] ?? const <Object?>[]) as List<Object?>)
      if (c case [final String ref, final int color])
        ExportedSubstanceColor(substanceRef: _ref(ref), colorArgb: color),
  ],
  reminders: [
    for (final m in _list(json, 'reminders'))
      ExportedReminder(
        id: _id(m['id']! as String),
        kind: ReminderKind.hydration,
        enabled: (m['enabled'] ?? false) as bool,
        schedule: {'hour': m['hour'] ?? 8},
        params: const {},
      ),
  ],
  settings: (json['settings'] ?? const <String, Object?>{}) as _Json,
);

const _addition = PwjOverallRating(ShulginOption.plus);

/// The file of [c]; a PsychonautWiki Journal one is imported at [minutes].
IncomingJournal _incoming(_Json c, [int minutes = 0]) {
  final document = _document(
    c['file']! as _Json,
    c['format'] == null ? 0 : minutes,
  );
  final additions = (c['additions'] ?? const <Object?>[]) as List<Object?>;
  if (c['format'] == null) {
    return IncomingJournal.fromDocument(
      document,
      format: ImportFormat.zadryaJson,
    );
  }
  expect(c['format'], ImportFormat.pwjJson.name);
  return IncomingJournal.fromPwj(
    PwjMappedJournal(
      experiences: document.experiences,
      customSubstances: document.customSubstances,
      customUnits: document.customUnits,
      substanceColors: document.substanceColors,
      noteAdditions: {
        for (final id in additions.cast<String>()) _id(id): const [_addition],
      },
    ),
  );
}

/// The catalog of the `imports` cases: MDMA, in mg.
final class _Catalog implements PwjCatalog {
  const new();

  @override
  String? canonicalName(String name) => name == 'MDMA' ? name : null;

  @override
  Iterable<String> doseUnits(String canonicalName) => const ['mg'];
}

/// [plan] as the cases write it.
_Json _view(ImportPlan plan) {
  // A copy is named after the record of the file it stands for.
  final copies = {
    for (final MapEntry(:key, :value) in {
      ...plan.customSubstanceIds,
      ...plan.customUnitIds,
    }.entries)
      if (!_short.hasMatch(value)) value: key,
  };
  String name(String id) {
    if (copies[id] case final original?) return 'copy of ${name(original)}';
    final match = _short.firstMatch(id);
    return match == null ? id : '${_kinds[int.parse(match[1]!)]}${match[2]}';
  }

  Map<String, String> names(Map<String, String> ids) => {
    for (final MapEntry(:key, :value) in ids.entries) name(key): name(value),
  };
  // Only references to custom records are worth naming.
  String of(String ref) => isUuidV7(ref) ? ' of ${name(ref)}' : '';
  String by(String? unit) => unit == null ? '' : ' by ${name(unit)}';
  String ingestion(Ingestion i) =>
      '${name(i.id)} in ${name(i.experienceId)}'
      '${of(i.substanceRef)}${by(i.customUnitId)}';
  final merge = plan.mode == ImportMode.merge;
  final view =
      <String, Object?>{
        'experiences': [for (final e in plan.experiences) name(e.id)],
        'ingestions': plan.ingestions.map(ingestion).toList(),
        'ratings': [
          for (final r in plan.ratings)
            '${name(r.id)} in ${name(r.experienceId)}',
        ],
        'timedNotes': [
          for (final n in plan.timedNotes)
            '${name(n.id)} in ${name(n.experienceId)}',
        ],
        'customSubstances': [for (final s in plan.customSubstances) name(s.id)],
        'customUnits': [
          for (final u in plan.customUnits)
            '${name(u.id)}${of(u.substanceRef)}',
        ],
        'colors': [
          for (final c in plan.substanceColors)
            '${name(c.substanceRef)} ${c.colorArgb}',
        ],
        'reminders': [
          for (final m in plan.reminders)
            '${name(m.id)} ${m.enabled ? 'on' : 'off'}',
        ],
        'counts': {
          for (final MapEntry(key: kind, value: c) in plan.counts.entries)
            if (c != const ImportCounts())
              kind.name: [
                c.inserted,
                c.alreadyHere,
                c.keptLocal,
                if (!merge) c.removed,
              ],
        },
        'deletes': [for (final kind in plan.deletes) kind.name],
        'sortAt': {
          for (final MapEntry(:key, :value) in plan.sortAtUpdates.entries)
            name(key): _minutes(value),
        },
        'experienceIds': names(plan.experienceIds),
        'customSubstanceIds': names(plan.customSubstanceIds),
        'customUnitIds': names(plan.customUnitIds),
        'notices': {
          for (final MapEntry(:key, :value) in plan.notices.entries)
            key.name: value,
        },
        'plannedHereTakenInFile': plan.plannedHereTakenInFile
            .map(name)
            .toList(),
        'additions': [for (final id in plan.noteAdditions.keys) name(id)]
          ..sort(),
      }..removeWhere(
        (_, value) => switch (value) {
          final List<Object?> list => list.isEmpty,
          final Map<String, Object?> map => map.isEmpty,
          _ => false,
        },
      );
  if (plan.settings case final settings?) view['settings'] = settings;
  return view;
}

/// [local] once [plan], a merge, is written.
ExportDocument _applied(ExportDocument local, ImportPlan plan) {
  List<T> of<T>(List<T> items, String id, String Function(T) experienceId) =>
      items.where((item) => experienceId(item) == id).toList();
  ExportedExperience record(Experience e, [ExportedExperience? held]) =>
      ExportedExperience(
        Experience(
          id: e.id,
          createdAt: e.createdAt,
          sortAt: plan.sortAtUpdates[e.id] ?? e.sortAt,
          title: e.title,
          locationText: e.locationText,
          notes: e.notes,
          isFavorite: e.isFavorite,
        ),
        ingestions: [
          ...?held?.ingestions,
          ...of(plan.ingestions, e.id, (i) => i.experienceId),
        ],
        ratings: [
          ...?held?.ratings,
          ...of(plan.ratings, e.id, (r) => r.experienceId),
        ],
        timedNotes: [
          ...?held?.timedNotes,
          ...of(plan.timedNotes, e.id, (n) => n.experienceId),
        ],
      );
  return ExportDocument(
    exportedAt: local.exportedAt,
    appVersion: local.appVersion,
    datasetVersion: local.datasetVersion,
    experiences: [
      for (final held in local.experiences) record(held.experience, held),
      for (final e in plan.experiences) record(e),
    ],
    customSubstances: [...local.customSubstances, ...plan.customSubstances],
    customUnits: [...local.customUnits, ...plan.customUnits],
    substanceColors: [...local.substanceColors, ...plan.substanceColors],
    reminders: [...local.reminders, ...plan.reminders],
  );
}

/// The import plan (docs/adr/0041-import-merge-and-replace.md), against
/// merge_cases.json.
void main() {
  group('merge', () {
    for (final c in _list(_cases, 'merge')) {
      test(c['name']! as String, () {
        expect(c['source'], isNotEmpty);
        final device = _document(c['device']! as _Json);
        final file = _incoming(c);
        final plan = planImport(device, file, ImportMode.merge);
        expect(_view(plan), c['expect']);

        // Every record of the file is counted once.
        int inFile(ImportRecordKind kind) => plan.counts[kind]!.inFile;
        expect(inFile(ImportRecordKind.experience), file.experiences.length);
        expect(
          inFile(ImportRecordKind.ingestion),
          file.experiences.expand((e) => e.ingestions).length,
        );
        expect(inFile(ImportRecordKind.customUnit), file.customUnits.length);
        expect(
          inFile(ImportRecordKind.customSubstance),
          file.customSubstances.length,
        );

        // The result keeps every rule of a journal, and the same file adds
        // nothing to it, imported at another moment.
        final merged = _applied(device, plan);
        checkExportRules(merged);
        final again = planImport(merged, _incoming(c, 5000), ImportMode.merge);
        for (final MapEntry(:key, :value) in again.counts.entries) {
          expect(value.inserted, 0, reason: '${key.name} on a second import');
        }
        expect(again.sortAtUpdates, isEmpty);
        expect(again.notices[ImportNotice.customUnitCopied], isNull);
      });
    }
  });

  group('imports', () {
    for (final c in _list(_cases, 'imports')) {
      test(c['name']! as String, () {
        expect(c['source'], isNotEmpty);
        var device = _document(const {});
        for (final step in _list(c, 'steps')) {
          final mapped = mapPwjFile(
            utf8.encode(jsonEncode(step['file'])),
            zoneId: 'Europe/Madrid',
            importedAt: _at(step['importedAt']),
            catalog: const _Catalog(),
          );
          final plan = planImport(
            device,
            IncomingJournal.fromPwj((mapped as PwjMapped).journal),
            ImportMode.merge,
          );
          expect(
            _view(plan)['counts'],
            step['expect'],
            reason: 'imported at ${step['importedAt']}',
          );
          device = _applied(device, plan);
          checkExportRules(device);
        }
      });
    }
  });

  group('replace', () {
    for (final c in _list(_cases, 'replace')) {
      test(c['name']! as String, () {
        expect(c['source'], isNotEmpty);
        final plan = planImport(
          _document(c['device']! as _Json),
          _incoming(c),
          ImportMode.replace,
        );
        expect(_view(plan), c['expect']);
      });
    }
  });

  group('range', () {
    for (final c in _list(_cases, 'range')) {
      for (final mode in ImportMode.values) {
        test('${c['name']} (${mode.name})', () {
          expect(c['source'], isNotEmpty);
          final plan = planImport(_document(const {}), _incoming(c), mode);
          int? minutes(DateTime? at) => at == null ? null : _minutes(at);
          expect([minutes(plan.firstAt), minutes(plan.lastAt)], c['expect']);
        });
      }
    }
  });

  test('the issues of the file are counts per kind, in both modes', () {
    final file = IncomingJournal.fromPwj(
      const PwjMappedJournal(
        issues: [
          PwjIssue(PwjIssueKind.zeroDose, 'experiences[0].ingestions[0]'),
          PwjIssue(PwjIssueKind.zoneAssumed, ''),
          PwjIssue(PwjIssueKind.zeroDose, 'experiences[0].ingestions[1]'),
        ],
      ),
    );
    for (final mode in ImportMode.values) {
      expect(planImport(_document(const {}), file, mode).fileIssues, {
        PwjIssueKind.zeroDose: 2,
        PwjIssueKind.zoneAssumed: 1,
      });
    }
  });

  test('counts compare by value and print', () {
    const counts = ImportCounts(inserted: 1, keptLocal: 2);
    expect(counts, const ImportCounts(inserted: 1, keptLocal: 2));
    expect(counts.hashCode, isNot(const ImportCounts().hashCode));
    expect('$counts', 'ImportCounts(+1, =0, !2, -0)');
  });

  // A nested scan over equal doses would take minutes here.
  test('a large file of equal doses is planned in linear time', () {
    const count = 60000;
    _Json journal(int from) => {
      'experiences': [
        {
          'id': 'e$from',
          'ingestions': [
            for (var i = 0; i < count; i++) {'id': 'i${from + i}'},
          ],
        },
      ],
    };
    final plan = planImport(
      _document(journal(1)),
      _incoming({'file': journal(count + 1)}),
      ImportMode.merge,
    );
    expect(
      plan.counts[ImportRecordKind.ingestion],
      const ImportCounts(alreadyHere: count),
    );
  }, timeout: const Timeout(Duration(seconds: 30)));
}
