// SPDX-License-Identifier: GPL-3.0-or-later

/// Writing and reading the export document
/// (docs/adr/0040-export-file-layout-and-versioning.md: The document,
/// Versions, Reading order and refusals).
library;

import 'dart:convert';

import 'package:zadrya/features/backup/domain/export_document.dart';
import 'package:zadrya/features/dataset/domain/json_schema.dart';
import 'package:zadrya/features/dataset/domain/strict_json.dart';
import 'package:zadrya/features/journal/domain/models/checks.dart';
import 'package:zadrya/features/journal/domain/models/custom_substance.dart';
import 'package:zadrya/features/journal/domain/models/custom_unit.dart';
import 'package:zadrya/features/journal/domain/models/experience.dart';
import 'package:zadrya/features/journal/domain/models/ingestion.dart';
import 'package:zadrya/features/journal/domain/models/ingestion_route.dart';
import 'package:zadrya/features/journal/domain/models/shulgin_rating.dart';
import 'package:zadrya/features/journal/domain/models/timed_note.dart';
import 'package:zadrya/features/reminders/domain/reminder.dart';

/// Why a document is refused, in the reading order of ADR 0040 (steps 8
/// to 10). The names match `test/fixtures/backup/`.
enum ExportRefusal {
  /// Not JSON that `parseStrictJson` accepts.
  invalidJson,

  /// A `formatVersion` above [currentExportFormatVersion].
  newerFormat,

  /// The document breaks the export schema.
  schemaInvalid,

  /// An identifier appears twice in one table.
  duplicateId,

  /// A `customUnitId` names no exported custom unit.
  unknownCustomUnit,

  /// A `substanceRef` shaped as a UUIDv7 names no exported custom substance.
  unknownCustomSubstance,

  /// Two `substanceColors` entries for one `substanceRef`.
  duplicateSubstanceColor,

  /// A record the journal value types refuse.
  invalidRecord,
}

/// Where a document breaks the export schema: the path and the keyword only.
/// The validator's message quotes the value, which may be private text, so
/// it is never kept.
typedef ExportSchemaViolation = ({String path, String keyword});

/// How many schema violations a reading stops at. One already refuses the
/// file, and a hostile file can hold millions
/// (docs/adr/0048-import-detection-and-reading.md, Bounds).
const maxSchemaViolations = 10;

/// The document is refused as a whole. It carries paths and schema keywords,
/// never the text of the document.
final class ExportDocumentException implements Exception {
  /// Creates the refusal, found at [path] when known.
  const new(this.refusal, {this.path, this.violations = const []});

  /// Why.
  final ExportRefusal refusal;

  /// Where in the document, such as `$.customUnits[0].substanceRef`.
  final String? path;

  /// The schema violations of [ExportRefusal.schemaInvalid], the first
  /// [maxSchemaViolations] at most.
  final List<ExportSchemaViolation> violations;

  @override
  String toString() =>
      'ExportDocumentException(${refusal.name}'
      '${path == null ? '' : ' at $path'})';
}

/// [document] as the canonical JSON map of the schema: every field in the
/// schema's order, a nullable field written as `null`, instants as integer
/// UTC milliseconds.
Map<String, Object?> encodeExportDocument(ExportDocument document) => {
  'formatVersion': document.formatVersion,
  'exportedAt': document.exportedAt.millisecondsSinceEpoch,
  'appVersion': document.appVersion,
  'datasetVersion': document.datasetVersion,
  'experiences': [for (final e in document.experiences) _experience(e)],
  'customSubstances': [
    for (final s in document.customSubstances)
      {
        'id': s.id,
        'name': s.name,
        'units': s.units,
        'description': s.description,
      },
  ],
  'customUnits': [
    for (final u in document.customUnits)
      {
        'id': u.id,
        'substanceRef': u.substanceRef,
        'name': u.name,
        'unit': u.unit,
        'dosePerUnit': u.dosePerUnit,
        'isEstimate': u.isEstimate,
        'archived': u.archived,
        'createdAt': u.createdAt.millisecondsSinceEpoch,
      },
  ],
  'substanceColors': [
    for (final c in document.substanceColors)
      {'substanceRef': c.substanceRef, 'colorArgb': c.colorArgb},
  ],
  'reminders': [
    for (final r in document.reminders)
      {
        'id': r.id,
        'kind': r.kind.name,
        'enabled': r.enabled,
        'schedule': r.schedule,
        'params': r.params,
      },
  ],
  'settings': document.settings,
};

/// [document] as UTF-8 JSON text.
List<int> exportDocumentBytes(ExportDocument document) =>
    utf8.encode(jsonEncode(encodeExportDocument(document)));

Map<String, Object?> _experience(ExportedExperience record) {
  final e = record.experience;
  return {
    'id': e.id,
    'title': e.title,
    'locationText': e.locationText,
    'notes': e.notes,
    'isFavorite': e.isFavorite,
    'createdAt': e.createdAt.millisecondsSinceEpoch,
    'sortAt': e.sortAt.millisecondsSinceEpoch,
    'ingestions': [
      for (final i in record.ingestions)
        {
          'id': i.id,
          'substanceRef': i.substanceRef,
          'route': i.route.name,
          'dose': i.dose,
          'units': i.units,
          'isEstimate': i.isEstimate,
          'estimateDeviation': i.estimateDeviation,
          'startAt': i.startAt.millisecondsSinceEpoch,
          'endAt': i.endAt?.millisecondsSinceEpoch,
          'tz': i.zoneId,
          'stomach': i.stomach,
          'consumerName': i.consumerName,
          'notes': i.notes,
          'isPlanned': i.isPlanned,
          'customUnitId': i.customUnitId,
        },
    ],
    'ratings': [
      for (final r in record.ratings)
        {
          'id': r.id,
          'at': r.at.millisecondsSinceEpoch,
          'option': r.option.storedName,
        },
    ],
    'timedNotes': [
      for (final n in record.timedNotes)
        {
          'id': n.id,
          'at': n.at.millisecondsSinceEpoch,
          'text': n.text,
          'colorArgb': n.colorArgb,
          'showInTimeline': n.showInTimeline,
        },
    ],
  };
}

/// Reads [bytes], the UTF-8 JSON of an export, validated against [schema]
/// (the compiled docs/export/zadrya-export-v1.schema.json), or throws an
/// [ExportDocumentException] at the first refusal, in the order of ADR 0040:
/// strict JSON, then `formatVersion` (read from the top-level object before
/// the schema), then the schema, then each record as its value type, then
/// [checkExportRules].
ExportDocument decodeExportDocument(
  List<int> bytes, {
  required JsonSchema schema,
}) {
  final Object? json;
  try {
    json = parseStrictJson(bytes);
  } on StrictJsonException {
    throw const ExportDocumentException(ExportRefusal.invalidJson);
  }
  return decodeExportDocumentJson(json, schema: schema);
}

/// Reads [json], already parsed with `parseStrictJson`, as
/// [decodeExportDocument] does after its first step: the import has parsed
/// the file to detect its format, and up to 50 MB are not parsed twice.
///
/// A whole number written as a decimal (`1.0`, `1e3`) is read as the integer
/// it is wherever the schema says `integer`, `formatVersion` included
/// (docs/adr/0048-import-detection-and-reading.md, Whole numbers).
ExportDocument decodeExportDocumentJson(
  Object? json, {
  required JsonSchema schema,
}) {
  if (json case {'formatVersion': final num version}
      when (wholeNumber(version) ?? 0) > currentExportFormatVersion) {
    throw const ExportDocumentException(
      ExportRefusal.newerFormat,
      path: r'$.formatVersion',
    );
  }
  final violations = schema.validate(json, limit: maxSchemaViolations);
  if (violations.isNotEmpty) {
    throw ExportDocumentException(
      ExportRefusal.schemaInvalid,
      path: violations.first.path,
      violations: List.unmodifiable([
        for (final v in violations) (path: v.path, keyword: v.keyword),
      ]),
    );
  }
  final Object? whole;
  try {
    whole = schema.withIntegers(json);
    // Its contract for an integer no double holds exactly; the bounds of the
    // published schema leave none.
    // ignore: avoid_catching_errors
  } on ArgumentError {
    throw const ExportDocumentException(ExportRefusal.invalidRecord);
  }
  final document = _Reader().document(whole! as Map<String, Object?>);
  checkExportRules(document);
  return document;
}

/// Builds the value types from a document the schema accepted and
/// `JsonSchema.withIntegers` converted. The casts below need both: the schema
/// alone also accepts `1.0` as an integer, which is a Dart double. A value
/// type's refusal becomes [ExportRefusal.invalidRecord] at the record's path.
final class _Reader {
  T _build<T>(String path, T Function() build) {
    try {
      return build();
      // The value types refuse with an ArgumentError by contract (ADR 0014).
      // ignore: avoid_catching_errors
    } on ArgumentError {
      throw ExportDocumentException(ExportRefusal.invalidRecord, path: path);
    }
  }

  static List<Map<String, Object?>> _list(Object? value) =>
      (value! as List<Object?>).cast<Map<String, Object?>>();

  static DateTime _instant(Object? millis) =>
      DateTime.fromMillisecondsSinceEpoch(millis! as int, isUtc: true);

  static double? _amount(Object? value) => (value as num?)?.toDouble();

  ExportDocument document(Map<String, Object?> json) {
    final experiences = _list(json['experiences']);
    final substances = _list(json['customSubstances']);
    final units = _list(json['customUnits']);
    final colors = _list(json['substanceColors']);
    final reminders = _list(json['reminders']);
    return _build(
      r'$',
      () => ExportDocument(
        exportedAt: _instant(json['exportedAt']),
        appVersion: json['appVersion']! as String,
        datasetVersion: json['datasetVersion']! as String,
        experiences: [
          for (final (i, e) in experiences.indexed)
            _experience(
              e,
              r'$.experiences'
              '[$i]',
            ),
        ],
        customSubstances: [
          for (final (i, s) in substances.indexed)
            _build(
              r'$.customSubstances'
              '[$i]',
              () => CustomSubstance(
                id: s['id']! as String,
                name: s['name']! as String,
                units: s['units']! as String,
                description: s['description']! as String,
              ),
            ),
        ],
        customUnits: [
          for (final (i, u) in units.indexed)
            _build(
              r'$.customUnits'
              '[$i]',
              () => CustomUnit(
                id: u['id']! as String,
                substanceRef: u['substanceRef']! as String,
                name: u['name']! as String,
                unit: u['unit']! as String,
                dosePerUnit: _amount(u['dosePerUnit']),
                isEstimate: u['isEstimate']! as bool,
                archived: u['archived']! as bool,
                createdAt: _instant(u['createdAt']),
              ),
            ),
        ],
        substanceColors: [
          for (final (i, c) in colors.indexed)
            _build(
              r'$.substanceColors'
              '[$i]',
              () => ExportedSubstanceColor(
                substanceRef: c['substanceRef']! as String,
                colorArgb: c['colorArgb']! as int,
              ),
            ),
        ],
        reminders: [
          for (final (i, r) in reminders.indexed)
            _build(r'$.reminders'
                '[$i]', () {
              final kind = ReminderKind.parse(r['kind']! as String);
              if (kind == null) {
                throw ArgumentError.value(r['kind'], 'kind', 'unknown');
              }
              return Reminder.fromJson(
                id: r['id']! as String,
                kind: kind,
                enabled: r['enabled']! as bool,
                schedule: r['schedule']! as Map<String, Object?>,
                params: r['params']! as Map<String, Object?>,
              );
            }),
        ],
        settings: json['settings']! as Map<String, Object?>,
      ),
    );
  }

  ExportedExperience _experience(Map<String, Object?> e, String path) {
    final experience = _build(
      path,
      () => Experience(
        id: e['id']! as String,
        title: e['title']! as String,
        locationText: e['locationText']! as String,
        notes: e['notes']! as String,
        isFavorite: e['isFavorite']! as bool,
        createdAt: _instant(e['createdAt']),
        sortAt: _instant(e['sortAt']),
      ),
    );
    final id = experience.id;
    return ExportedExperience(
      experience,
      ingestions: [
        for (final (i, x) in _list(e['ingestions']).indexed)
          _build(
            '$path.ingestions[$i]',
            () => Ingestion(
              id: x['id']! as String,
              experienceId: id,
              substanceRef: x['substanceRef']! as String,
              route: IngestionRoute.parse(x['route']! as String),
              dose: _amount(x['dose']),
              units: x['units']! as String,
              isEstimate: x['isEstimate']! as bool,
              estimateDeviation: _amount(x['estimateDeviation']),
              startAt: _instant(x['startAt']),
              endAt: x['endAt'] == null ? null : _instant(x['endAt']),
              zoneId: x['tz']! as String,
              stomach: x['stomach'] as String?,
              consumerName: x['consumerName'] as String?,
              notes: x['notes']! as String,
              isPlanned: x['isPlanned']! as bool,
              customUnitId: x['customUnitId'] as String?,
            ),
          ),
      ],
      ratings: [
        for (final (i, r) in _list(e['ratings']).indexed)
          _build('$path.ratings[$i]', () {
            final option = ShulginOption.parse(r['option']! as String);
            if (option == null) {
              throw ArgumentError.value(r['option'], 'option', 'unknown');
            }
            return ShulginRating(
              id: r['id']! as String,
              experienceId: id,
              at: _instant(r['at']),
              option: option,
            );
          }),
      ],
      timedNotes: [
        for (final (i, n) in _list(e['timedNotes']).indexed)
          _build(
            '$path.timedNotes[$i]',
            () => TimedNote(
              id: n['id']! as String,
              experienceId: id,
              at: _instant(n['at']),
              text: n['text']! as String,
              colorArgb: n['colorArgb']! as int,
              showInTimeline: n['showInTimeline']! as bool,
            ),
          ),
      ],
    );
  }
}

/// Throws an [ExportDocumentException] at the first place, in document
/// order, where [document] breaks a rule of ADR 0040 that the schema cannot
/// state: an identifier repeated in one table ([ExportRefusal.duplicateId]),
/// a `customUnitId` that names no exported unit
/// ([ExportRefusal.unknownCustomUnit]), a `substanceRef` shaped as a UUIDv7
/// that names no exported custom substance
/// ([ExportRefusal.unknownCustomSubstance]), or a second color for one
/// `substanceRef` ([ExportRefusal.duplicateSubstanceColor]).
///
/// The exporter runs it too, so it never writes a file its reader refuses.
void checkExportRules(ExportDocument document) {
  final substanceIds = {for (final s in document.customSubstances) s.id};
  final unitIds = {for (final u in document.customUnits) u.id};

  Never refuse(ExportRefusal refusal, String path) =>
      throw ExportDocumentException(refusal, path: path);

  void unique(Set<String> seen, String id, String path) {
    if (!seen.add(id)) refuse(ExportRefusal.duplicateId, path);
  }

  void known(String substanceRef, String path) {
    if (isUuidV7(substanceRef) && !substanceIds.contains(substanceRef)) {
      refuse(ExportRefusal.unknownCustomSubstance, path);
    }
  }

  final experiences = <String>{};
  final ingestions = <String>{};
  final ratings = <String>{};
  final notes = <String>{};
  for (final (e, record) in document.experiences.indexed) {
    final at =
        r'$.experiences'
        '[$e]';
    unique(experiences, record.experience.id, '$at.id');
    for (final (i, ingestion) in record.ingestions.indexed) {
      final path = '$at.ingestions[$i]';
      unique(ingestions, ingestion.id, '$path.id');
      known(ingestion.substanceRef, '$path.substanceRef');
      if (ingestion.customUnitId case final unit?
          when !unitIds.contains(unit)) {
        refuse(ExportRefusal.unknownCustomUnit, '$path.customUnitId');
      }
    }
    for (final (i, rating) in record.ratings.indexed) {
      unique(ratings, rating.id, '$at.ratings[$i].id');
    }
    for (final (i, note) in record.timedNotes.indexed) {
      unique(notes, note.id, '$at.timedNotes[$i].id');
    }
  }
  final substances = <String>{};
  for (final (i, s) in document.customSubstances.indexed) {
    unique(
      substances,
      s.id,
      r'$.customSubstances'
      '[$i].id',
    );
  }
  final units = <String>{};
  for (final (i, u) in document.customUnits.indexed) {
    final path =
        r'$.customUnits'
        '[$i]';
    unique(units, u.id, '$path.id');
    known(u.substanceRef, '$path.substanceRef');
  }
  final colored = <String>{};
  for (final (i, c) in document.substanceColors.indexed) {
    final path =
        r'$.substanceColors'
        '[$i].substanceRef';
    known(c.substanceRef, path);
    if (!colored.add(c.substanceRef)) {
      refuse(ExportRefusal.duplicateSubstanceColor, path);
    }
  }
  final reminders = <String>{};
  for (final (i, r) in document.reminders.indexed) {
    unique(
      reminders,
      r.id,
      r'$.reminders'
      '[$i].id',
    );
    if (r is FrequencyAlert) {
      known(
        r.substanceRef,
        r'$.reminders'
        '[$i].params.substanceRef',
      );
    }
  }
}
