// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/features/backup/domain/export_document.dart';
import 'package:zadrya/features/backup/domain/import_format.dart';
import 'package:zadrya/features/backup/domain/import_plan.dart';
import 'package:zadrya/features/backup/domain/incoming_journal.dart';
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
import 'package:zadrya/features/reminders/domain/reminder.dart';

/// A JSON object of the cases.
typedef Json = Map<String, Object?>;

/// merge_cases.json: short journals, described in its `$comment`.
final Json mergeCases = jsonDecode(
  File('test/fixtures/backup/merge_cases.json').readAsStringSync(),
) as Json;

/// The objects of [json] under [key], none when absent.
List<Json> jsonList(Json json, String key) =>
    ((json[key] ?? const <Object?>[]) as List<Object?>).cast<Json>();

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

/// The moment [minutes] and [ms] milliseconds after the fixed one of the
/// cases.
DateTime mergeTime(Object? minutes, [Object? ms]) => _start.add(
  Duration(minutes: (minutes ?? 0) as int, milliseconds: (ms ?? 0) as int),
);

/// The minutes of [at] after that moment.
int mergeMinutes(DateTime at) => at.difference(_start).inMinutes;

ExportedExperience _experience(Json json) {
  final id = _id(json['id']! as String);
  final ingestions = [
    for (final i in jsonList(json, 'ingestions'))
      Ingestion(
        id: _id(i['id']! as String),
        experienceId: id,
        substanceRef: _ref((i['substance'] ?? 'LSD') as String),
        route: IngestionRoute.parse((i['route'] ?? 'oral') as String),
        dose: i.containsKey('dose') ? (i['dose'] as num?)?.toDouble() : 100,
        units: (i['units'] ?? 'µg') as String,
        startAt: mergeTime(i['at'], i['ms']),
        endAt: i['end'] == null ? null : mergeTime(i['end']),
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
      createdAt: mergeTime(json['createdAt']),
      sortAt: experienceSortAt(ingestions) ?? mergeTime(json['sortAt']),
      title: (json['title'] ?? '') as String,
      locationText: (json['place'] ?? '') as String,
      isFavorite: (json['favorite'] ?? false) as bool,
      notes: (json['text'] ?? '') as String,
    ),
    ingestions: ingestions,
    ratings: [
      for (final r in jsonList(json, 'ratings'))
        ShulginRating(
          id: _id(r['id']! as String),
          experienceId: id,
          at: mergeTime(r['at']),
          option: ShulginOption.parse(r['option']! as String)!,
        ),
    ],
    timedNotes: [
      for (final n in jsonList(json, 'notes'))
        TimedNote(
          id: _id(n['id']! as String),
          experienceId: id,
          at: mergeTime(n['at']),
          text: n['text']! as String,
          colorArgb: (n['color'] ?? 0) as int,
          showInTimeline: (n['timeline'] ?? true) as bool,
        ),
    ],
  );
}

/// [json] as a journal; [filled] is the creation date, in minutes, of the
/// units without one, as the PsychonautWiki Journal mapping fills it.
ExportDocument mergeDocument(Json json, [int filled = 0]) => ExportDocument(
  exportedAt: _start,
  appVersion: '1.0.0',
  datasetVersion: '1.0.0',
  experiences: jsonList(json, 'experiences').map(_experience),
  customSubstances: [
    for (final s in jsonList(json, 'customSubstances'))
      CustomSubstance(
        id: _id(s['id']! as String),
        name: s['name']! as String,
        units: s['units']! as String,
        description: (s['description'] ?? '') as String,
      ),
  ],
  customUnits: [
    for (final u in jsonList(json, 'customUnits'))
      CustomUnit(
        id: _id(u['id']! as String),
        substanceRef: _ref((u['substance'] ?? 'MDMA') as String),
        name: (u['name'] ?? 'pill') as String,
        unit: (u['unit'] ?? 'pill') as String,
        dosePerUnit: (u['perUnit'] as num?)?.toDouble(),
        isEstimate: (u['isEstimate'] ?? false) as bool,
        archived: (u['archived'] ?? false) as bool,
        createdAt: mergeTime(u['createdAt'] ?? filled),
      ),
  ],
  substanceColors: [
    for (final c in (json['colors'] ?? const <Object?>[]) as List<Object?>)
      if (c case [final String ref, final int color])
        ExportedSubstanceColor(substanceRef: _ref(ref), colorArgb: color),
  ],
  reminders: [
    for (final m in jsonList(json, 'reminders'))
      switch (m['substance']) {
        final String substance => FrequencyAlert(
          id: _id(m['id']! as String),
          enabled: (m['enabled'] ?? false) as bool,
          substanceRef: _ref(substance),
          uses: 3,
          windowDays: 30,
        ),
        _ => HydrationReminder(
          id: _id(m['id']! as String),
          enabled: (m['enabled'] ?? false) as bool,
          everyMinutes: (m['every'] ?? 60) as int,
        ),
      },
  ],
  settings: (json['settings'] ?? const <String, Object?>{}) as Json,
);

const _addition = PwjOverallRating(ShulginOption.plus);

/// The file of [c]; a PsychonautWiki Journal one is imported at [minutes].
IncomingJournal mergeIncoming(Json c, [int minutes = 0]) {
  final document = mergeDocument(
    c['file']! as Json,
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

/// [journal] after the user wrote other titles and notes, as [edits] gives them
/// by experience: `[title, notes]`.
ExportDocument mergeEdited(ExportDocument journal, Json edits) {
  final texts = {
    for (final MapEntry(:key, :value) in edits.entries)
      _id(key): (value! as List<Object?>).cast<String>(),
  };
  return appliedTo(
    journal,
    ImportPlan(
      mode: ImportMode.merge,
      counts: const {},
      experienceTexts: {
        for (final MapEntry(:key, value: [title, notes]) in texts.entries)
          key: ExperienceText(title: title, notes: notes),
      },
    ),
  );
}

/// The ids of the doses [c] confirms as taken.
Set<String> mergeTaken(Json c) => {
  for (final id in (c['taken'] ?? const <Object?>[]) as List<Object?>)
    _id(id! as String),
};

/// The catalog of the `imports` cases: MDMA, in mg.
final class MdmaCatalog implements PwjCatalog {
  const new();

  @override
  String? canonicalName(String name) => name == 'MDMA' ? name : null;

  @override
  Iterable<String> doseUnits(String canonicalName) => const ['mg'];
}

/// [id] as the cases write it, `i1`; one the test did not make stays as it is.
String mergeName(String id) {
  final match = _short.firstMatch(id);
  return match == null ? id : '${_kinds[int.parse(match[1]!)]}${match[2]}';
}

/// [plan] as the cases write it.
Json planView(ImportPlan plan) {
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
    return mergeName(id);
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
  String dose(Ingestion i) => '${mergeMinutes(i.startAt)} ${i.dose} ${i.units}';
  String version(PlannedHereTaken d) => d.isSameRecord
      ? dose(d.inFile)
      : 'as ${name(d.inFile.id)} ${dose(d.inFile)}';
  String asked(PlannedHereTaken d) => [
    '${name(d.id)}: ${dose(d.here)}${by(d.unitHere?.id)}',
    'in the file ${version(d)}${by(d.unitInFile?.id)}',
    if (d.noteAdditions.isNotEmpty)
      'adding ${d.noteAdditions.length} to its notes',
    if (d.takenHere case final same?) 'taken here as ${name(same.id)}',
  ].join(', ');
  String updated(Ingestion i) => [
    '${ingestion(i)}: ${dose(i)} ${i.route.name}',
    if (i.isPlanned) 'planned',
    if (i.endAt case final end?) 'to ${mergeMinutes(end)}',
    if (i.isEstimate) 'estimate ${i.estimateDeviation}',
    ?i.stomach,
    ?i.consumerName,
    if (i.zoneId != 'Europe/Madrid') i.zoneId,
    if (i.notes.isNotEmpty) i.notes,
  ].join(', ');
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
            [
              '${name(m.id)} ${m.enabled ? 'on' : 'off'}',
              if (m is FrequencyAlert) of(m.substanceRef),
            ].join(),
        ],
        'counts': {
          for (final MapEntry(key: kind, value: c) in plan.counts.entries)
            if (c != const ImportCounts())
              kind.name: [
                c.inserted,
                c.alreadyHere,
                c.keptLocal,
                if (merge && c.updated > 0) c.updated,
                if (!merge) c.removed,
              ],
        },
        'deletes': [for (final kind in plan.deletes) kind.name],
        'reminderDeletes': plan.reminderDeletes.map(name).toList(),
        'sortAt': {
          for (final MapEntry(:key, :value) in plan.sortAtUpdates.entries)
            name(key): mergeMinutes(value),
        },
        'experienceIds': names(plan.experienceIds),
        'customSubstanceIds': names(plan.customSubstanceIds),
        'customUnitIds': names(plan.customUnitIds),
        'notices': {
          for (final MapEntry(:key, :value) in plan.notices.entries)
            key.name: value,
        },
        'plannedHereTakenInFile': plan.plannedHereTakenInFile
            .map(asked)
            .toList(),
        'updates': plan.ingestionUpdates.map(updated).toList(),
        'texts': {
          for (final MapEntry(:key, :value) in plan.experienceTexts.entries)
            name(key): [value.title, value.notesWith(titleLabel: 'Title')],
        },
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
ExportDocument appliedTo(
  ExportDocument local,
  ImportPlan plan, {
  String titleLabel = 'Title',
}) {
  final updates = {for (final i in plan.ingestionUpdates) i.id: i};
  List<T> of<T>(List<T> items, String id, String Function(T) experienceId) =>
      items.where((item) => experienceId(item) == id).toList();
  ExportedExperience record(Experience e, [ExportedExperience? held]) =>
      ExportedExperience(
        Experience(
          id: e.id,
          createdAt: e.createdAt,
          sortAt: plan.sortAtUpdates[e.id] ?? e.sortAt,
          title: plan.experienceTexts[e.id]?.title ?? e.title,
          locationText: e.locationText,
          notes:
              plan.experienceTexts[e.id]?.notesWith(titleLabel: titleLabel) ??
              e.notes,
          isFavorite: e.isFavorite,
        ),
        ingestions: [
          for (final i in held?.ingestions ?? const <Ingestion>[])
            updates[i.id] ?? i,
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
    substanceColors: [
      for (final held in local.substanceColors)
        if (!plan.substanceColors.any(
          (c) => c.substanceRef == held.substanceRef,
        ))
          held,
      ...plan.substanceColors,
    ],
    reminders: [...local.reminders, ...plan.reminders],
  );
}
