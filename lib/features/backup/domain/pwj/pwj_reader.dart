// SPDX-License-Identifier: GPL-3.0-or-later

/// Reads a PsychonautWiki Journal v11.11 export with v11.11's own rules
/// (docs/pwj-export-format.md; docs/adr/0042-pwj-import-mapping.md,
/// Reading): unknown keys are ignored, an omitted field takes its default, a
/// field without a default is required, `null` is accepted only where the
/// field is nullable, instants are numbers truncated toward zero, an unknown
/// rating reads as four plus, and an unknown route, color or stomach
/// fullness refuses the file. It is stricter than v11.11 where Zadrya
/// cannot keep the value or the bytes are not plain JSON (below).
library;

import 'package:meta/meta.dart';
import 'package:zadrya/features/backup/domain/pwj/pwj_color.dart';
import 'package:zadrya/features/backup/domain/pwj/pwj_export.dart';
import 'package:zadrya/features/dataset/domain/models/substance_dataset.dart';
import 'package:zadrya/features/dataset/domain/strict_json.dart';
import 'package:zadrya/features/journal/domain/models/shulgin_rating.dart';

/// Why a file is refused as a PsychonautWiki Journal export, in the order a
/// reader meets them. [notPwjExport] says the file is something else;
/// every other refusal says it is a damaged export.
enum PwjRefusal {
  /// Not strict JSON (`parseStrictJson`): not UTF-8, a byte order mark, a
  /// repeated key, a number out of range, or anything after the value.
  invalidJson,

  /// JSON, but not the shape of an export ([looksLikePwjExport]).
  notPwjExport,

  /// A field without a default is missing.
  missingField,

  /// A value of the wrong JSON type: a quoted number or boolean, a decimal
  /// custom unit id, or an id outside 32 bits.
  wrongType,

  /// `null` where the field is not nullable.
  unexpectedNull,

  /// A route, color or stomach fullness that v11.11 does not know.
  unknownValue,

  /// An instant outside the range of a Dart `DateTime` (about 275,000 years
  /// around 1970).
  instantOutOfRange,

  /// Blank text where Zadrya needs a name: a substance, a custom unit's
  /// name or unit, a custom substance's name or units.
  blankText,
}

/// The result of [readPwjExport].
sealed class PwjReading {
  /// Base constructor.
  const new();
}

/// The file is a v11.11 export.
final class PwjRead extends PwjReading {
  /// Accepts [export].
  const new(this.export);

  /// The export.
  final PwjExport export;
}

/// The file is refused.
final class PwjRefused extends PwjReading {
  /// Refuses with [refusal] at [path].
  const new(this.refusal, [this.path = '']);

  /// Why.
  final PwjRefusal refusal;

  /// Where, such as `experiences[0].ingestions[2].time`; empty for the
  /// whole file. For logs and tests, never shown as is.
  final String path;
}

/// The four keys of `JournalExport`.
const pwjExportKeys = {
  'experiences',
  'substanceCompanions',
  'customSubstances',
  'customUnits',
};

/// Whether [json] (as `parseStrictJson` returns it) has the shape of a
/// PsychonautWiki Journal export: an object without Zadrya's
/// `formatVersion` that is empty (the export of an empty journal) or has
/// at least one key of `JournalExport`. A cheap check for the format
/// detection: it reads no value. Any other object is refused, unlike
/// v11.11, which reads it as an empty journal and replaces the user's data
/// with nothing (docs/SPEC.md, Import flow, step 3).
bool looksLikePwjExport(Object? json) =>
    json is Map<String, Object?> &&
    !json.containsKey('formatVersion') &&
    (json.isEmpty || json.keys.any(pwjExportKeys.contains));

/// Reads [bytes] as a v11.11 export.
PwjReading readPwjExport(List<int> bytes) {
  final Object? json;
  try {
    json = parseStrictJson(bytes);
  } on StrictJsonException {
    return const PwjRefused(PwjRefusal.invalidJson);
  }
  return readPwjExportJson(json);
}

/// Reads [json], already parsed with `parseStrictJson`, as a v11.11 export.
PwjReading readPwjExportJson(Object? json) {
  if (!looksLikePwjExport(json)) {
    return const PwjRefused(PwjRefusal.notPwjExport);
  }
  try {
    return PwjRead(_export(_Fields(json! as Map<String, Object?>, '')));
  } on _Refusal catch (refusal) {
    return PwjRefused(refusal.refusal, refusal.path);
  }
}

@immutable
final class _Refusal implements Exception {
  const new(this.refusal, this.path);
  final PwjRefusal refusal;
  final String path;
}

/// A value seen at [path].
typedef _Convert<T> = T Function(Object value, String path);

/// The fields of one serialized object.
final class _Fields {
  new(this._map, this._path);

  final Map<String, Object?> _map;
  final String _path;

  String _at(String key) => _path.isEmpty ? key : '$_path.$key';

  /// A field without a default, not nullable.
  T required<T>(String key, _Convert<T> convert) {
    if (!_map.containsKey(key)) {
      throw _Refusal(PwjRefusal.missingField, _at(key));
    }
    final value = _map[key];
    if (value == null) throw _Refusal(PwjRefusal.unexpectedNull, _at(key));
    return convert(value, _at(key));
  }

  /// A nullable field without a default: present, possibly null.
  T? requiredOrNull<T>(String key, _Convert<T> convert) {
    if (!_map.containsKey(key)) {
      throw _Refusal(PwjRefusal.missingField, _at(key));
    }
    final value = _map[key];
    return value == null ? null : convert(value, _at(key));
  }

  /// A field with a non-null default.
  T orDefault<T>(String key, _Convert<T> convert, T fallback) {
    if (!_map.containsKey(key)) return fallback;
    final value = _map[key];
    if (value == null) throw _Refusal(PwjRefusal.unexpectedNull, _at(key));
    return convert(value, _at(key));
  }

  /// A nullable field with a default ([fallback] when left out).
  T? optional<T>(String key, _Convert<T> convert, {T? fallback}) {
    if (!_map.containsKey(key)) return fallback;
    final value = _map[key];
    return value == null ? null : convert(value, _at(key));
  }

  /// A list field defaulting to empty, each item read by [item].
  List<T> list<T>(String key, T Function(_Fields fields) item) {
    final raw = orDefault<List<Object?>>(key, _list, const []);
    return [
      for (var i = 0; i < raw.length; i++)
        item(_object(raw[i], '${_at(key)}[$i]')),
    ];
  }
}

Never _wrong(String path) => throw _Refusal(PwjRefusal.wrongType, path);

List<Object?> _list(Object value, String path) =>
    value is List<Object?> ? value : _wrong(path);

_Fields _object(Object? value, String path) {
  if (value == null) throw _Refusal(PwjRefusal.unexpectedNull, path);
  return value is Map<String, Object?> ? _Fields(value, path) : _wrong(path);
}

String _string(Object value, String path) =>
    value is String ? value : _wrong(path);

String _name(Object value, String path) {
  final text = _string(value, path);
  if (text.trim().isEmpty) throw _Refusal(PwjRefusal.blankText, path);
  return text;
}

bool _bool(Object value, String path) => value is bool ? value : _wrong(path);

double _double(Object value, String path) =>
    value is num ? value.toDouble() : _wrong(path);

/// A Kotlin `Int`: a JSON integer within 32 bits.
int _int(Object value, String path) {
  if (value is! int || value < -0x80000000 || value > 0x7FFFFFFF) {
    return _wrong(path);
  }
  return value;
}

/// The most milliseconds from 1970 a `DateTime` holds.
const _maxMillis = 8640000000000000;

/// `Instant.ofEpochMilli(decodeDouble().toLong())`: any number, truncated
/// toward zero.
DateTime _instant(Object value, String path) {
  if (value is! num) return _wrong(path);
  final whole = value.toDouble().truncateToDouble();
  if (whole.abs() > _maxMillis) {
    throw _Refusal(PwjRefusal.instantOutOfRange, path);
  }
  return DateTime.fromMillisecondsSinceEpoch(whole.toInt(), isUtc: true);
}

T _known<T>(T? value, String path) =>
    value ?? (throw _Refusal(PwjRefusal.unknownValue, path));

AdministrationRoute _route(Object value, String path) =>
    _known(parsePwjRoute(_string(value, path)), path);

PwjColor _color(Object value, String path) =>
    _known(PwjColor.parse(_string(value, path)), path);

PwjStomachFullness _stomach(Object value, String path) =>
    _known(PwjStomachFullness.parse(_string(value, path)), path);

/// `ShulginRatingOptionSerializer`: an unknown raw value is four plus.
ShulginOption _rating(Object value, String path) =>
    pwjRatingOptions[_string(value, path)] ?? ShulginOption.fourPlus;

PwjExport _export(_Fields f) => PwjExport(
  experiences: f.list('experiences', _experience),
  substanceCompanions: f.list('substanceCompanions', _companion),
  customSubstances: f.list('customSubstances', _customSubstance),
  customUnits: f.list('customUnits', _customUnit),
);

PwjExperience _experience(_Fields f) => PwjExperience(
  title: f.required('title', _string),
  text: f.required('text', _string),
  // Default Instant.now(): null here, so the result never depends on the
  // moment of reading; the mapping picks the fallback.
  creationDate: f.optional('creationDate', _instant),
  sortDate: f.required('sortDate', _instant),
  isFavorite: f.orDefault('isFavorite', _bool, false),
  ingestions: f.list('ingestions', _ingestion),
  location: f.optional('location', (value, path) {
    return _location(_object(value, path));
  }),
  ratings: f.list('ratings', _ratingOf),
  timedNotes: f.list('timedNotes', _timedNote),
);

PwjIngestion _ingestion(_Fields f) => PwjIngestion(
  substanceName: f.required('substanceName', _name),
  time: f.required('time', _instant),
  endTime: f.requiredOrNull('endTime', _instant),
  creationDate: f.optional('creationDate', _instant),
  administrationRoute: f.required('administrationRoute', _route),
  dose: f.optional('dose', _double),
  isDoseAnEstimate: f.required('isDoseAnEstimate', _bool),
  estimatedDoseStandardDeviation: f.optional(
    'estimatedDoseStandardDeviation',
    _double,
  ),
  units: f.optional('units', _string),
  notes: f.optional('notes', _string),
  stomachFullness: f.optional('stomachFullness', _stomach),
  consumerName: f.optional('consumerName', _string),
  customUnitId: f.optional('customUnitId', _int),
);

PwjRating _ratingOf(_Fields f) => PwjRating(
  option: f.required('option', _rating),
  time: f.optional('time', _instant),
  creationDate: f.optional('creationDate', _instant),
);

PwjTimedNote _timedNote(_Fields f) => PwjTimedNote(
  creationDate: f.required('creationDate', _instant),
  time: f.required('time', _instant),
  note: f.required('note', _string),
  color: f.required('color', _color),
  isPartOfTimeline: f.required('isPartOfTimeline', _bool),
);

PwjLocation _location(_Fields f) => PwjLocation(
  name: f.required('name', _string),
  latitude: f.optional('latitude', _double),
  longitude: f.optional('longitude', _double),
);

PwjSubstanceCompanion _companion(_Fields f) => PwjSubstanceCompanion(
  substanceName: f.required('substanceName', _string),
  color: f.required('color', _color),
);

PwjCustomSubstance _customSubstance(_Fields f) => PwjCustomSubstance(
  name: f.required('name', _name),
  units: f.required('units', _name),
  description: f.required('description', _string),
);

PwjCustomUnit _customUnit(_Fields f) => PwjCustomUnit(
  id: f.orDefault('id', _int, 0),
  substanceName: f.required('substanceName', _name),
  name: f.required('name', _name),
  creationDate: f.optional('creationDate', _instant),
  administrationRoute: f.required('administrationRoute', _route),
  dose: f.optional('dose', _double),
  estimatedDoseStandardDeviation: f.optional(
    'estimatedDoseStandardDeviation',
    _double,
  ),
  isEstimate: f.required('isEstimate', _bool),
  isArchived: f.required('isArchived', _bool),
  unit: f.required('unit', _name),
  unitPlural: f.requiredOrNull('unitPlural', _string),
  originalUnit: f.required('originalUnit', _string),
  note: f.required('note', _string),
);
