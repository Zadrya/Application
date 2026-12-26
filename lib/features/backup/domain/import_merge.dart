// SPDX-License-Identifier: GPL-3.0-or-later

/// The merge of docs/adr/0041-import-merge-and-replace.md (UC-12).
library;

import 'dart:convert';

import 'package:zadrya/core/domain/substance_colors.dart';
import 'package:zadrya/features/backup/domain/export_document.dart';
import 'package:zadrya/features/backup/domain/import_format.dart';
import 'package:zadrya/features/backup/domain/import_plan.dart';
import 'package:zadrya/features/backup/domain/import_texts.dart';
import 'package:zadrya/features/backup/domain/import_totals.dart';
import 'package:zadrya/features/backup/domain/incoming_journal.dart';
import 'package:zadrya/features/backup/domain/pwj/pwj_ids.dart';
import 'package:zadrya/features/backup/domain/pwj/pwj_mapping.dart';
import 'package:zadrya/features/journal/domain/consumer_names.dart';
import 'package:zadrya/features/journal/domain/experience_grouping.dart';
import 'package:zadrya/features/journal/domain/models/custom_substance.dart';
import 'package:zadrya/features/journal/domain/models/custom_unit.dart';
import 'package:zadrya/features/journal/domain/models/experience.dart';
import 'package:zadrya/features/journal/domain/models/ingestion.dart';
import 'package:zadrya/features/journal/domain/models/shulgin_rating.dart';
import 'package:zadrya/features/journal/domain/models/timed_note.dart';
import 'package:zadrya/features/reminders/domain/reminder.dart';
import 'package:zadrya/features/substances/domain/dose/mass_unit.dart';

/// The plan of adding to the journal [local] what [incoming] has and it lacks;
/// nothing on the device is deleted, and only the planned doses confirmed in
/// [taken] (`planImport`) and the text of merged experiences change. Every
/// match by id or content is a hash lookup; similar doses are compared only
/// within their time slots.
ImportPlan planMerge(
  ExportDocument local,
  IncomingJournal incoming, {
  Set<String> taken = const {},
}) => _Merge(local, incoming, taken).plan();

/// Local records by a content key. Each is handed out once, so one record on
/// the device never stands for two of the file.
final class _Pool<T> {
  /// Takes [locals] in order, by [key], without the ones [reserved] for a
  /// record of the file with the same id.
  new(List<T> locals, Object Function(T) key, [bool Function(T)? reserved]) {
    for (final local in locals.reversed) {
      if (reserved != null && reserved(local)) continue;
      (_free[key(local)] ??= []).add(local);
    }
  }

  final _free = <Object, List<T>>{};

  T? take(Object key) {
    final free = _free[key];
    return free == null || free.isEmpty ? null : free.removeLast();
  }
}

/// An ingestion of the file, with the device's references, and the place of
/// its experience in the file.
typedef _FileDose = ({int experience, Ingestion ingestion});

/// The ingestions with one dose key.
final class _SameDose {
  final file = <_FileDose>[];
  final local = <Ingestion>[];

  /// Whether every one on the device is in the same experience.
  bool get inOneExperience => local.every(
    (ingestion) => ingestion.experienceId == local.first.experienceId,
  );
}

enum _Outcome { inserted, alreadyHere, keptLocal, updated }

/// The namespace of the ids of copies (ADR 0041, Copies).
final _copyIds = PwjIds(utf8.encode('zadrya/import-copy/v1'));

final _epoch = DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);

const _microgram = 'µg';

String _fold(String name) => oneLine(name).toLowerCase();

/// [dose] rounded to 15 significant digits. One so large that rounding makes
/// it infinite stays as it is, and adding zero makes -0.0 the same key as 0.0.
double? _rounded(double? dose) {
  if (dose == null) return null;
  final rounded = roundDose(dose);
  return (rounded.isFinite ? rounded : dose) + 0.0;
}

/// A dose as a key: equal for equal amounts, rounded to 15 significant
/// digits and with masses in micrograms; null when unknown.
(double, String)? _amount(double? dose, String units) {
  final rounded = _rounded(dose);
  if (rounded == null) return null;
  final micrograms = convertDose(rounded, from: units, to: _microgram);
  // A mass too large to convert stays as written: infinity would make two
  // different doses equal.
  return micrograms == null || !micrograms.isFinite
      ? (rounded, units)
      : (micrograms, _microgram);
}

/// What makes two ingestions the same dose (docs/SPEC.md, UC-12): substance,
/// start, dose and person. A count of custom units is the same dose only in
/// the same unit.
Object _doseKey(Ingestion ingestion) {
  final amount = _amount(ingestion.dose, ingestion.units);
  return (
    ingestion.substanceRef,
    ingestion.startAt.millisecondsSinceEpoch,
    amount,
    amount == null ? null : ingestion.customUnitId,
    consumerKey(ingestion.consumerName),
  );
}

/// How far apart the starts of two similar doses can be (ADR 0041, Similar
/// doses).
const similarDoseWindow = Duration(minutes: 30);

/// The least part of the larger of two similar doses that the smaller one is.
const _similarDosePart = 0.8;

/// The amount [ingestion] holds, to compare similar doses: a count of [unit],
/// its custom unit, is the amount it stands for, or only a count when that is
/// not known. Null for an unknown dose.
(double, String)? _amountHeld(Ingestion ingestion, CustomUnit? unit) {
  final count = _rounded(ingestion.dose);
  final unitId = ingestion.customUnitId;
  if (count == null || unitId == null) {
    return _amount(ingestion.dose, ingestion.units);
  }
  final held = count * (unit?.dosePerUnit ?? double.infinity);
  // An id is no unit of mass: such a count only compares with its own unit.
  return held.isFinite ? _amount(held, ingestion.units) : (count, unitId);
}

/// How much two amounts differ, as a part of the larger one; null when they
/// cannot be compared or differ too much to be similar.
double? _doseGap((double, String)? a, (double, String)? b) {
  // Two unknown doses are as equal as they are in [_doseKey].
  if (a == null && b == null) return 0;
  if (a == null || b == null || a.$2 != b.$2) return null;
  if (a.$1 == b.$1) return 0;
  final (small, large) = a.$1 < b.$1 ? (a.$1, b.$1) : (b.$1, a.$1);
  // Rounded, so that 100 against 125 is at the limit and not a hair off it.
  return small >= roundDose(large * _similarDosePart)
      ? 1 - small / large
      : null;
}

/// A dose on the device similar to one of the file, and how far from it.
typedef _Similar = ({Ingestion local, int milliseconds, double doseGap});

/// The nearest first: in time, then in dose, then by id, so that no order of
/// records decides.
int _byNearness(_Similar a, _Similar b) {
  final time = a.milliseconds.compareTo(b.milliseconds);
  if (time != 0) return time;
  final dose = a.doseGap.compareTo(b.doseGap);
  return dose != 0 ? dose : a.local.id.compareTo(b.local.id);
}

/// Doses on the device, to find those similar to one of the file: the same
/// substance and person, a start at most [similarDoseWindow] away, and nearly
/// the same dose (ADR 0041, Similar doses). Only the doses of about that time
/// are compared.
final class _SimilarDoses {
  new(Iterable<Ingestion> locals, this._units) {
    for (final local in locals) {
      (_bySlot[_key(local, _slot(local))] ??= []).add(local);
    }
  }

  /// The custom units, by the id they have on the device.
  final Map<String, CustomUnit> _units;
  final _bySlot = <Object, List<Ingestion>>{};

  static int _slot(Ingestion ingestion) =>
      (ingestion.startAt.millisecondsSinceEpoch /
              similarDoseWindow.inMilliseconds)
          .floor();

  static Object _key(Ingestion ingestion, int slot) =>
      (ingestion.substanceRef, consumerKey(ingestion.consumerName), slot);

  (double, String)? _held(Ingestion ingestion) =>
      _amountHeld(ingestion, _units[ingestion.customUnitId]);

  /// The ones similar to [ingestion], which has the device's references.
  List<_Similar> to(Ingestion ingestion) {
    if (_bySlot.isEmpty) return const [];
    final slot = _slot(ingestion);
    final found = <_Similar>[];
    for (final near in [slot - 1, slot, slot + 1]) {
      for (final local
          in _bySlot[_key(ingestion, near)] ?? const <Ingestion>[]) {
        final apart = local.startAt.difference(ingestion.startAt).abs();
        if (apart > similarDoseWindow) continue;
        if (_doseGap(_held(local), _held(ingestion)) case final gap?) {
          found.add((
            local: local,
            milliseconds: apart.inMilliseconds,
            doseGap: gap,
          ));
        }
      }
    }
    return found;
  }
}

/// Whether a dose counted in [a] is the same amount counted in [b].
bool _sameUnitMeaning(CustomUnit a, CustomUnit b) =>
    a.substanceRef == b.substanceRef &&
    _rounded(a.dosePerUnit) == _rounded(b.dosePerUnit) &&
    a.isEstimate == b.isEstimate;

Object _unitKey(CustomUnit unit) => (
  unit.substanceRef,
  _fold(unit.name),
  _fold(unit.unit),
  _rounded(unit.dosePerUnit),
  unit.isEstimate,
);

Object _substanceKey(CustomSubstance substance) =>
    (_fold(substance.name), substance.units.trim());

Object _ratingKey(ShulginRating rating) =>
    (rating.experienceId, rating.at.millisecondsSinceEpoch, rating.option);

Object _noteKey(TimedNote note) =>
    (note.experienceId, note.at.millisecondsSinceEpoch, note.text);

/// One merge; [plan] runs once.
final class _Merge {
  new(this._local, this._file, this._taken);

  final ExportDocument _local;
  final IncomingJournal _file;

  /// The planned doses on the device the user confirmed as taken.
  final Set<String> _taken;

  final Map<ImportRecordKind, Map<_Outcome, int>> _tally = {
    for (final kind in ImportRecordKind.values)
      kind: {for (final outcome in _Outcome.values) outcome: 0},
  };
  final _notices = <ImportNotice, int>{};

  /// Ids in the file to ids on the device, the ones that differ. A copy is
  /// here from the start, and taken out when nothing needs it.
  final _substanceIds = <String, String>{};
  final _unitIds = <String, String>{};

  final _newSubstances = <CustomSubstance>[];
  final _newUnits = <CustomUnit>[];

  /// The copies to insert if an inserted record uses them, by their new id.
  final _substanceCopies = <String, ({String fileId, CustomSubstance copy})>{};
  final _unitCopies = <String, ({String fileId, CustomUnit copy})>{};

  void _count(ImportRecordKind kind, _Outcome outcome) =>
      _tally[kind]!.update(outcome, (n) => n + 1);

  void _countSame(ImportRecordKind kind, {required bool same}) =>
      _count(kind, same ? _Outcome.alreadyHere : _Outcome.keptLocal);

  void _notice(ImportNotice notice) =>
      _notices.update(notice, (n) => n + 1, ifAbsent: () => 1);

  String _ref(String ref) => _substanceIds[ref] ?? ref;

  ImportPlan plan() {
    _mapSubstances();
    _mapUnits();
    final journal = _JournalMerge(this)..run();
    if (!journal.plannedHereTakenInFile
        .map((dose) => dose.id)
        .toSet()
        .containsAll(_taken)) {
      throw const NotPlannedHereException();
    }
    _insertUsedCopies([
      ...journal.ingestions,
      ...journal.ingestionUpdates,
    ], _newReminders());
    final colors = _colors();
    final reminders = _reminders();
    final (first, last) = dateRangeOf(_file);
    return ImportPlan(
      mode: ImportMode.merge,
      counts: {
        for (final MapEntry(:key, :value) in _tally.entries)
          key: ImportCounts(
            inserted: value[_Outcome.inserted]!,
            alreadyHere: value[_Outcome.alreadyHere]!,
            keptLocal: value[_Outcome.keptLocal]!,
            updated: value[_Outcome.updated]!,
          ),
      },
      customSubstances: _newSubstances,
      customUnits: _newUnits,
      experiences: journal.experiences,
      ingestions: journal.ingestions,
      ratings: journal.ratings,
      timedNotes: journal.timedNotes,
      substanceColors: colors,
      reminders: reminders,
      ingestionUpdates: journal.ingestionUpdates,
      experienceTexts: journal.experienceTexts,
      sortAtUpdates: journal.sortAtUpdates,
      noteAdditions: journal.noteAdditions,
      experienceIds: journal.experienceIds,
      plannedHereTakenInFile: journal.plannedHereTakenInFile,
      customSubstanceIds: _substanceIds,
      customUnitIds: _unitIds,
      notices: _notices,
      fileIssues: countIssues(_file),
      firstAt: first,
      lastAt: last,
      leavesSettings: _file.settings != null,
      fileHidesNames: _file.settings?[hideNamesSetting] == true,
    );
  }

  void _mapSubstances() {
    const kind = ImportRecordKind.customSubstance;
    final byId = {for (final s in _local.customSubstances) s.id: s};
    final fileIds = {for (final s in _file.customSubstances) s.id};
    final pool = _Pool(
      _local.customSubstances,
      _substanceKey,
      (s) => fileIds.contains(s.id),
    );
    for (final substance in _file.customSubstances) {
      final local = byId[substance.id];
      if (local == null) {
        final match = pool.take(_substanceKey(substance));
        if (match == null) {
          _newSubstances.add(substance);
          _count(kind, _Outcome.inserted);
        } else {
          _substanceIds[substance.id] = match.id;
          _countSame(
            kind,
            same:
                match.name == substance.name &&
                match.description == substance.description,
          );
        }
        continue;
      }
      if (local.units.trim() == substance.units.trim()) {
        _countSame(kind, same: local == substance);
        continue;
      }
      final id = _copyId(
        ['customSubstance', substance.id, substance.units.trim()],
        (id) => switch (byId[id]) {
          null => !fileIds.contains(id),
          final held => held.units.trim() == substance.units.trim(),
        },
      );
      _substanceIds[substance.id] = id;
      if (byId.containsKey(id)) {
        _count(kind, _Outcome.alreadyHere);
      } else {
        _substanceCopies[id] = (
          fileId: substance.id,
          copy: CustomSubstance(
            id: id,
            name: substance.name,
            units: substance.units,
            description: substance.description,
          ),
        );
      }
    }
  }

  void _mapUnits() {
    const kind = ImportRecordKind.customUnit;
    final byId = {for (final u in _local.customUnits) u.id: u};
    final fileIds = {for (final u in _file.customUnits) u.id};
    final pool = _Pool(
      _local.customUnits,
      _unitKey,
      (u) => fileIds.contains(u.id),
    );
    for (final source in _file.customUnits) {
      final unit = _withRef(source, source.id, _ref(source.substanceRef));
      final local = byId[unit.id];
      if (local == null) {
        final match = pool.take(_unitKey(unit));
        if (match == null) {
          _newUnits.add(unit);
          _count(kind, _Outcome.inserted);
        } else {
          _unitIds[unit.id] = match.id;
          _countSame(
            kind,
            same:
                match.name == unit.name &&
                match.unit == unit.unit &&
                match.archived == unit.archived,
          );
        }
        continue;
      }
      if (_sameUnitMeaning(local, unit)) {
        _countSame(
          kind,
          same:
              local.name == unit.name &&
              local.unit == unit.unit &&
              local.archived == unit.archived &&
              // The mapping fills a missing creation date with the import's.
              (_isPwj || local.createdAt == unit.createdAt),
        );
        continue;
      }
      final id = _copyId(
        [
          'customUnit',
          unit.id,
          unit.substanceRef,
          _rounded(unit.dosePerUnit),
          unit.isEstimate,
        ],
        (id) => switch (byId[id]) {
          null => !fileIds.contains(id),
          final held => _sameUnitMeaning(held, unit),
        },
      );
      _unitIds[unit.id] = id;
      if (byId.containsKey(id)) {
        _count(kind, _Outcome.alreadyHere);
      } else {
        _unitCopies[id] = (
          fileId: unit.id,
          copy: _withRef(unit, id, unit.substanceRef),
        );
      }
    }
  }

  bool get _isPwj => _file.format == ImportFormat.pwjJson;

  /// The custom units an ingestion of the device or the file can be counted
  /// in, by the id they have on the device; for [_JournalMerge], once the
  /// units are mapped.
  late final Map<String, CustomUnit> _units = {
    for (final unit in _newUnits) unit.id: unit,
    for (final MapEntry(key: id, value: (fileId: _, :copy))
        in _unitCopies.entries)
      id: copy,
    for (final unit in _local.customUnits) unit.id: unit,
  };

  /// The id of the copy named by [key]: the first one [fits] accepts. It
  /// depends on the content alone, never on a creation date, which the mapping
  /// may fill with the moment of import: importing the file again finds the
  /// copy instead of making another.
  static String _copyId(List<Object?> key, bool Function(String) fits) {
    for (var attempt = 0; ; attempt++) {
      final id = _copyIds.id(jsonEncode([...key, attempt]), _epoch);
      if (fits(id)) return id;
    }
  }

  static CustomUnit _withRef(CustomUnit unit, String id, String ref) =>
      unit.id == id && unit.substanceRef == ref
      ? unit
      : CustomUnit(
          id: id,
          substanceRef: ref,
          name: unit.name,
          unit: unit.unit,
          createdAt: unit.createdAt,
          dosePerUnit: unit.dosePerUnit,
          isEstimate: unit.isEstimate,
          archived: unit.archived,
        );

  /// Adds the copies the records written use; the others count as
  /// conflicts, and their references go to the device's record.
  void _insertUsedCopies(List<Ingestion> ingestions, List<Reminder> reminders) {
    final usedUnits = {for (final i in ingestions) ?i.customUnitId};
    for (final MapEntry(key: id, value: (:fileId, :copy))
        in _unitCopies.entries) {
      if (usedUnits.contains(id)) {
        _newUnits.add(copy);
        _count(ImportRecordKind.customUnit, _Outcome.inserted);
        _notice(ImportNotice.customUnitCopied);
      } else {
        _unitIds.remove(fileId);
        _count(ImportRecordKind.customUnit, _Outcome.keptLocal);
      }
    }
    final usedSubstances = {
      for (final i in ingestions) i.substanceRef,
      for (final u in _newUnits) u.substanceRef,
      for (final r in reminders)
        if (r is FrequencyAlert) r.substanceRef,
    };
    for (final MapEntry(key: id, value: (:fileId, :copy))
        in _substanceCopies.entries) {
      if (usedSubstances.contains(id)) {
        _newSubstances.add(copy);
        _count(ImportRecordKind.customSubstance, _Outcome.inserted);
        _notice(ImportNotice.customSubstanceCopied);
      } else {
        _substanceIds.remove(fileId);
        _count(ImportRecordKind.customSubstance, _Outcome.keptLocal);
      }
    }
  }

  List<ExportedSubstanceColor> _colors() {
    final colors = {
      for (final c in _local.substanceColors) c.substanceRef: c.colorArgb,
    };
    final added = <ExportedSubstanceColor>[];
    for (final color in _file.substanceColors) {
      final ref = _ref(color.substanceRef);
      final held = colors[ref];
      if (held != null) {
        // Nobody chose a color that Zadrya did, on either side: it is no
        // conflict, and one that somebody chose takes its place (ADR 0066).
        final isSame =
            SubstanceColor.isAssigned(color.colorArgb) ||
            held == color.colorArgb;
        if (isSame || !SubstanceColor.isAssigned(held)) {
          _countSame(ImportRecordKind.substanceColor, same: isSame);
          continue;
        }
      }
      colors[ref] = color.colorArgb;
      added.add(
        ExportedSubstanceColor(substanceRef: ref, colorArgb: color.colorArgb),
      );
      _count(
        ImportRecordKind.substanceColor,
        held == null ? _Outcome.inserted : _Outcome.updated,
      );
    }
    return added;
  }

  /// The reminders of the file, off and with the device's references.
  Iterable<Reminder> _fileReminders() =>
      (_file.reminders ?? const <Reminder>[]).map((source) {
        final reminder = switchedOff(source);
        return reminder is FrequencyAlert
            ? reminder.withSubstance(_ref(reminder.substanceRef))
            : reminder;
      });

  List<Reminder> _newReminders() {
    final held = {for (final r in _local.reminders) r.id};
    return [
      for (final r in _fileReminders())
        if (!held.contains(r.id)) r,
    ];
  }

  List<Reminder> _reminders() {
    final byId = {for (final r in _local.reminders) r.id: switchedOff(r)};
    for (final reminder in _fileReminders()) {
      if (byId[reminder.id] case final held?) {
        _countSame(ImportRecordKind.reminder, same: held == reminder);
      } else {
        _count(ImportRecordKind.reminder, _Outcome.inserted);
      }
    }
    return _newReminders();
  }
}

/// The title and notes of an experience on the device while experiences of the
/// file merge into it.
final class _MergedText {
  new(Experience experience)
    : title = experience.title,
      notes = experience.notes;

  String title;
  String notes;
  final added = <AddedText>[];
  bool changed = false;

  /// The notes so far, to look for a text in; the label of a title does not
  /// matter.
  String get _all => ExperienceText(
    title: title,
    notes: notes,
    added: added,
  ).notesWith(titleLabel: '');

  /// Brings the text of [source]; what it did with each part that is new.
  List<ImportNotice> add(Experience source) {
    final done = <ImportNotice>[];
    if (title.trim().isEmpty && source.title.trim().isNotEmpty) {
      title = source.title.trim();
      done.add(ImportNotice.textFilled);
    } else if (oneLine(source.title) != oneLine(title) &&
        !holdsTitle(_all, source.title)) {
      added.add(AddedTitle(oneLine(source.title)));
      done.add(ImportNotice.textAdded);
    }
    if (notes.trim().isEmpty && source.notes.trim().isNotEmpty) {
      notes = source.notes.trim();
      done.add(ImportNotice.textFilled);
    } else if (!holdsText(_all, source.notes)) {
      added.add(AddedNotes(source.notes.trim()));
      done.add(ImportNotice.textAdded);
    }
    if (done.isNotEmpty) changed = true;
    return done;
  }
}

/// The part of a merge about experiences and what they hold.
final class _JournalMerge {
  new(this._merge);

  final _Merge _merge;

  final experiences = <Experience>[];
  final ingestions = <Ingestion>[];
  final ratings = <ShulginRating>[];
  final timedNotes = <TimedNote>[];
  final ingestionUpdates = <Ingestion>[];
  final sortAtUpdates = <String, DateTime>{};
  final _texts = <String, _MergedText>{};
  final noteAdditions = <String, List<PwjNoteAddition>>{};
  final experienceIds = <String, String>{};
  final plannedHereTakenInFile = <PlannedHereTaken>[];

  Map<String, ExperienceText> get experienceTexts => {
    for (final MapEntry(key: id, value: text) in _texts.entries)
      if (text.changed)
        id: ExperienceText(
          title: text.title,
          notes: text.notes,
          added: text.added,
        ),
  };

  late final Map<String, ExportedExperience> _localById = {
    for (final record in _merge._local.experiences)
      record.experience.id: record,
  };

  /// The ingestion on the device each one of the file is, by its id in the
  /// file; the ones without an entry are new.
  final _known = <String, Ingestion>{};

  /// The planned dose on the device each dose of the file that is new may be,
  /// by its id in the file: the ones to ask about.
  final _maybePlanned = <String, Ingestion>{};

  /// For each experience of the file, how many of its ingestions each
  /// experience on the device has.
  late final List<Map<String, int>> _shared = [
    for (final _ in _merge._file.experiences) <String, int>{},
  ];

  void run() {
    final incoming = _merge._file.experiences;
    // With their references as they are on the device.
    final mapped = [
      for (final record in incoming) record.ingestions.map(_mapped).toList(),
    ];
    _matchIngestions(mapped);
    _matchSimilar(mapped);

    final targets = _targets();
    // In the experiences they go into.
    final ratingsOf = [
      for (final (i, record) in incoming.indexed)
        [
          for (final rating in record.ratings)
            _ratingIn(rating, targets[i]?.id ?? rating.experienceId),
        ],
    ];
    final notesOf = [
      for (final (i, record) in incoming.indexed)
        [
          for (final note in record.timedNotes)
            _noteIn(note, targets[i]?.id ?? note.experienceId),
        ],
    ];
    final knownRatings = _match<ShulginRating>(
      file: ratingsOf,
      local: _merge._local.experiences.map((record) => record.ratings),
      id: (rating) => rating.id,
      alike: [_ratingKey],
    );
    final knownNotes = _match<TimedNote>(
      file: notesOf,
      local: _merge._local.experiences.map((record) => record.timedNotes),
      id: (note) => note.id,
      alike: [
        (note) => (_noteKey(note), note.colorArgb, note.showInTimeline),
        (note) => (_noteKey(note), note.colorArgb),
        _noteKey,
      ],
    );
    final gained = <String, List<Ingestion>>{};
    for (final (i, record) in incoming.indexed) {
      final target = targets[i];
      final experienceId = _addExperience(record.experience, target);
      for (final (j, ingestion) in mapped[i].indexed) {
        final source = record.ingestions[j];
        final planned = _maybePlanned[ingestion.id];
        if (planned != null) _ask(planned, ingestion);
        if (_known[ingestion.id] case final local?) {
          if (planned == null) {
            _countKnown(local, source, ingestion, experienceId);
          } else {
            _confirm(planned, ingestion);
          }
          continue;
        }
        final added = _with(ingestion, experienceId: experienceId);
        ingestions.add(added);
        _keepAdditions(added.id);
        _merge._count(ImportRecordKind.ingestion, _Outcome.inserted);
        if (target != null) (gained[experienceId] ??= []).add(added);
      }
      for (final rating in ratingsOf[i]) {
        _addRating(rating, knownRatings[rating.id]);
      }
      for (final note in notesOf[i]) {
        _addNote(note, knownNotes[note.id]);
      }
    }
    final updates = {for (final i in ingestionUpdates) i.id: i};
    for (final id in {
      ...gained.keys,
      for (final i in ingestionUpdates) i.experienceId,
    }) {
      final local = _localById[id]!;
      final sortAt = experienceSortAt([
        for (final i in local.ingestions) updates[i.id] ?? i,
        ...?gained[id],
      ])!;
      if (sortAt != local.experience.sortAt) sortAtUpdates[id] = sortAt;
    }
  }

  Ingestion _mapped(Ingestion ingestion) => _with(
    ingestion,
    substanceRef: _merge._ref(ingestion.substanceRef),
    customUnitId: _merge._unitIds[ingestion.customUnitId],
  );

  /// Finds what the device already has: by id first, whatever the content,
  /// then by dose. Doses the device has in one experience only go first:
  /// they tell where an experience of the file belongs, which decides
  /// between equal doses in several.
  void _matchIngestions(List<List<Ingestion>> mapped) {
    final byId = {
      for (final record in _merge._local.experiences)
        for (final local in record.ingestions) local.id: local,
    };
    final fileIds = <String>{};
    final doses = <Object, _SameDose>{};
    for (final (i, group) in mapped.indexed) {
      for (final ingestion in group) {
        fileIds.add(ingestion.id);
        final dose = (experience: i, ingestion: ingestion);
        if (byId[ingestion.id] case final local?) {
          _know(dose, local);
        } else {
          (doses[_doseKey(ingestion)] ??= _SameDose()).file.add(dose);
        }
      }
    }
    for (final local in byId.values) {
      if (!fileIds.contains(local.id)) doses[_doseKey(local)]?.local.add(local);
    }
    final spread = <_SameDose>[];
    for (final dose in doses.values) {
      if (dose.local.isEmpty) continue;
      // By id, so the order of the file never decides which one is left.
      dose.file.sort((a, b) => a.ingestion.id.compareTo(b.ingestion.id));
      if (dose.inOneExperience) {
        _matchDose(dose, null);
      } else {
        spread.add(dose);
      }
    }
    if (spread.isEmpty) return;
    final near = _targets();
    for (final dose in spread) {
      _matchDose(dose, near);
    }
  }

  /// The doses on the device that are no dose of the file, [planned] or taken;
  /// once the ingestions are matched.
  List<Ingestion> _spare({required bool planned}) {
    final known = {for (final local in _known.values) local.id};
    return [
      for (final record in _merge._local.experiences)
        for (final local in record.ingestions)
          if (local.isPlanned == planned && !known.contains(local.id)) local,
    ];
  }

  /// The taken ones, for the question about a planned one: by dose, and to
  /// find a similar one.
  late final List<Ingestion> _spareTaken = _spare(planned: false);
  late final _equalTaken = _Pool<Ingestion>(_spareTaken, _doseKey);
  late final _similarTaken = _SimilarDoses(_spareTaken, _merge._units);

  /// The dose already taken on the device that [ingestion] may be. Each equal
  /// one is named once while there are others; then the nearest is, also when
  /// another question names it.
  Ingestion? _takenHere(Ingestion ingestion) {
    if (_equalTaken.take(_doseKey(ingestion)) case final equal?) return equal;
    _Similar? nearest;
    for (final similar in _similarTaken.to(ingestion)) {
      if (nearest == null || _byNearness(similar, nearest) < 0) {
        nearest = similar;
      }
    }
    return nearest?.local;
  }

  /// Pairs the doses of the file taken and still new with the similar ones the
  /// device only plans, one for one, the nearest first (ADR 0041, Similar
  /// doses). A pair is a question, and only one the user confirmed is a match.
  void _matchSimilar(List<List<Ingestion>> mapped) {
    final planned = _SimilarDoses(_spare(planned: true), _merge._units);
    final pairs =
        <(_FileDose, _Similar)>[
          for (final (i, group) in mapped.indexed)
            for (final ingestion in group)
              if (!ingestion.isPlanned && !_known.containsKey(ingestion.id))
                for (final similar in planned.to(ingestion))
                  ((experience: i, ingestion: ingestion), similar),
        ]..sort((a, b) {
          final near = _byNearness(a.$2, b.$2);
          return near != 0
              ? near
              : a.$1.ingestion.id.compareTo(b.$1.ingestion.id);
        });
    final used = <String>{};
    for (final (dose, (:local, milliseconds: _, doseGap: _)) in pairs) {
      final id = dose.ingestion.id;
      if (_maybePlanned.containsKey(id) || !used.add(local.id)) continue;
      _maybePlanned[id] = local;
      if (_merge._taken.contains(local.id)) _know(dose, local);
    }
  }

  void _know(_FileDose dose, Ingestion local) {
    _known[dose.ingestion.id] = local;
    _shared[dose.experience].update(
      local.experienceId,
      (n) => n + 1,
      ifAbsent: () => 1,
    );
  }

  /// Matches the ingestions of [dose]. The device's planned doses are never
  /// a match for one that was taken, and the file's planned ones come last,
  /// so they never use up the match of a taken one.
  void _matchDose(_SameDose dose, List<Experience?>? near) {
    List<_FileDose> file({required bool planned}) => [
      for (final d in dose.file)
        if (d.ingestion.isPlanned == planned) d,
    ];
    List<Ingestion> local({required bool planned}) => [
      for (final i in dose.local)
        if (i.isPlanned == planned) i,
    ];
    final (_, taken) = _pair(file(planned: false), local(planned: false), near);
    final (planned, _) = _pair(file(planned: true), local(planned: true), near);
    _pair(planned, taken, near);
  }

  /// Pairs [file] with [local] one for one, the most alike first, so that a
  /// dose is not hidden by one that differs while its equal is added; among
  /// equally alike ones, those in the experience of [near] first. Returns
  /// what is left of both.
  (List<_FileDose>, List<Ingestion>) _pair(
    List<_FileDose> file,
    List<Ingestion> local,
    List<Experience?>? near,
  ) {
    final alike = <Object Function(Ingestion)>[
      (i) => (_details(i), i.notes, _hasAdditions(i.id)),
      (i) => (i.route, i.endAt, i.isEstimate, _deviation(i)),
      (i) => i.route,
      (_) => true,
    ];
    var fileLeft = file;
    var localLeft = local;
    for (final key in alike) {
      for (final inPlace in [if (near != null) true, false]) {
        if (fileLeft.isEmpty || localLeft.isEmpty) return (fileLeft, localLeft);
        final pool = _Pool<Ingestion>(
          localLeft,
          (i) => (key(i), inPlace ? i.experienceId : null),
        );
        final unmatched = <_FileDose>[];
        final used = <String>{};
        for (final dose in fileLeft) {
          final place = inPlace ? near![dose.experience]?.id : null;
          final match = inPlace && place == null
              ? null
              : pool.take((key(dose.ingestion), place));
          if (match == null) {
            unmatched.add(dose);
          } else {
            used.add(match.id);
            _know(dose, match);
          }
        }
        fileLeft = unmatched;
        localLeft = [
          for (final i in localLeft)
            if (!used.contains(i.id)) i,
        ];
      }
    }
    return (fileLeft, localLeft);
  }

  (double, String)? _deviation(Ingestion ingestion) =>
      _amount(ingestion.estimateDeviation, ingestion.units);

  /// What a dose has besides its dose key, its notes and its plan. A
  /// PsychonautWiki Journal file has no zone: it is the import's.
  Object _details(Ingestion ingestion) => (
    ingestion.route,
    ingestion.endAt,
    ingestion.isEstimate,
    _deviation(ingestion),
    ingestion.stomach,
    _merge._isPwj ? null : ingestion.zoneId,
  );

  bool _hasAdditions(String id) => _merge._file.noteAdditions.containsKey(id);

  List<Experience?> _targets() => [
    for (final (i, record) in _merge._file.experiences.indexed)
      _target(record.experience.id, _shared[i]),
  ];

  /// The experience on the device that the one with [id] in the file merges
  /// into: the one with its id, else the one that has most of its ingestions,
  /// by [shared] (on a tie the one created first, then the smallest id); null
  /// when it is new.
  Experience? _target(String id, Map<String, int> shared) {
    if (_localById[id] case final same?) return same.experience;
    Experience? best;
    for (final id in shared.keys) {
      final candidate = _localById[id]!.experience;
      if (best == null || _isBetter(candidate, best, shared)) best = candidate;
    }
    return best;
  }

  static bool _isBetter(Experience a, Experience b, Map<String, int> shared) {
    final count = shared[a.id]!.compareTo(shared[b.id]!);
    if (count != 0) return count > 0;
    // Not the sort time: a dose this import adds may change it, and the next
    // import of the file would choose another.
    final created = a.createdAt.compareTo(b.createdAt);
    return created != 0 ? created < 0 : a.id.compareTo(b.id) < 0;
  }

  /// Adds [source], or counts it when it merges into [target]; the id its
  /// records get.
  String _addExperience(Experience source, Experience? target) {
    const kind = ImportRecordKind.experience;
    if (target == null) {
      experiences.add(source);
      _keepAdditions(source.id);
      _merge._count(kind, _Outcome.inserted);
      return source.id;
    }
    if (target.id == source.id) {
      _merge._countSame(
        kind,
        same:
            target.title == source.title &&
            target.locationText == source.locationText &&
            target.isFavorite == source.isFavorite &&
            target.createdAt == source.createdAt &&
            _sameNotes(target.notes, source.notes, source.id),
      );
      return target.id;
    }
    // Two experiences logged apart: the title and notes are brought together.
    // The place and the mark stay, and an addition is not written; they are a
    // conflict when the file's has what the device's lacks.
    experienceIds[source.id] = target.id;
    final brought = (_texts[target.id] ??= _MergedText(target)).add(source)
      ..forEach(_merge._notice);
    final place = source.locationText;
    if ((place.trim().isNotEmpty && place != target.locationText) ||
        (source.isFavorite && !target.isFavorite) ||
        _hasAdditions(source.id)) {
      _merge._count(kind, _Outcome.keptLocal);
    } else {
      _merge._count(
        kind,
        brought.isEmpty ? _Outcome.alreadyHere : _Outcome.updated,
      );
    }
    return target.id;
  }

  /// Counts an ingestion the device has as [local]; [source] is as in the
  /// file, [ingestion] with the device's references.
  void _countKnown(
    Ingestion local,
    Ingestion source,
    Ingestion ingestion,
    String experienceId,
  ) {
    if (local.id != source.id) {
      _merge._countSame(
        ImportRecordKind.ingestion,
        same:
            _details(local) == _details(ingestion) &&
            local.isPlanned == ingestion.isPlanned &&
            local.notes == ingestion.notes &&
            !_hasAdditions(source.id),
      );
      return;
    }
    if (local.isPlanned && !ingestion.isPlanned) {
      if (local.substanceRef == ingestion.substanceRef) {
        _ask(local, ingestion);
        if (_merge._taken.contains(local.id)) {
          _confirm(local, ingestion);
          return;
        }
      }
      _merge._notice(ImportNotice.plannedHereTakenInFile);
    }
    _merge._countSame(
      ImportRecordKind.ingestion,
      same:
          _details(local) == _details(_filled(ingestion, local)) &&
          local.isPlanned == ingestion.isPlanned &&
          local.experienceId == experienceId &&
          // A unit or substance that differs is counted there, not again for
          // every dose that refers to it.
          (local.substanceRef == ingestion.substanceRef ||
              local.substanceRef == source.substanceRef) &&
          (local.customUnitId == ingestion.customUnitId ||
              local.customUnitId == source.customUnitId) &&
          local.startAt == ingestion.startAt &&
          _amount(local.dose, local.units) ==
              _amount(ingestion.dose, ingestion.units) &&
          (ingestion.dose != null || local.units == ingestion.units) &&
          sameConsumer(local.consumerName, ingestion.consumerName) &&
          (holdsText(local.notes, source.notes) ||
              _sameNotes(local.notes, source.notes, source.id)),
    );
  }

  /// Asks whether the planned dose [local] was taken as [inFile] says.
  void _ask(Ingestion local, Ingestion inFile) {
    final takenHere = _takenHere(inFile);
    plannedHereTakenInFile.add(
      PlannedHereTaken(
        here: local,
        inFile: inFile,
        unitHere: _merge._units[local.customUnitId],
        unitInFile: _merge._units[inFile.customUnitId],
        takenHere: takenHere,
        unitTakenHere: _merge._units[takenHere?.customUnitId],
        noteAdditions: _merge._file.noteAdditions[inFile.id] ?? const [],
      ),
    );
  }

  /// Makes the planned dose [local] the one [inFile] says was taken.
  void _confirm(Ingestion local, Ingestion inFile) {
    ingestionUpdates.add(_asTaken(local, inFile));
    _keepAdditions(inFile.id, of: local.id);
    _merge._count(ImportRecordKind.ingestion, _Outcome.updated);
  }

  /// The planned dose [local] once the user confirmed it was taken as
  /// [inFile] says: the file's version, with what only the device has.
  Ingestion _asTaken(Ingestion local, Ingestion inFile) {
    final taken = _filled(inFile, local);
    return Ingestion(
      id: local.id,
      experienceId: local.experienceId,
      substanceRef: local.substanceRef,
      route: taken.route,
      units: taken.units,
      startAt: taken.startAt,
      // A PsychonautWiki Journal file has no zone: it is the import's.
      zoneId: _merge._isPwj ? local.zoneId : taken.zoneId,
      dose: taken.dose,
      isEstimate: taken.isEstimate,
      estimateDeviation: taken.estimateDeviation,
      endAt: taken.endAt,
      stomach: taken.stomach,
      consumerName: sameConsumer(local.consumerName, taken.consumerName)
          ? local.consumerName
          : taken.consumerName,
      notes: holdsText(local.notes, taken.notes)
          ? local.notes
          : addToNotes(local.notes, [taken.notes]),
      customUnitId: taken.customUnitId,
    );
  }

  /// [inFile] with the stomach fullness and, for the same start, the end of
  /// [local] where it has none: what a file lacks is no other version.
  static Ingestion _filled(Ingestion inFile, Ingestion local) => _with(
    inFile,
    endAt: inFile.startAt == local.startAt ? local.endAt : null,
    stomach: local.stomach,
  );

  /// Whether the notes [here] are the notes [inFile] of the record [id]: the
  /// same text, followed by its additions when an earlier import wrote them.
  bool _sameNotes(String here, String inFile, String id) =>
      _hasAdditions(id) ? here.startsWith(inFile) : here == inFile;

  /// Keeps the additions the file has for its record [id] for the record [of]
  /// on the device, which has the same id unless given.
  void _keepAdditions(String id, {String? of}) {
    if (_merge._file.noteAdditions[id] case final additions?) {
      noteAdditions[of ?? id] = additions;
    }
  }

  /// The record on the device each one of [file] is, by its id in the file:
  /// the one with its [id], else one with the same key, one for one, by each
  /// key of [alike] in turn, the most alike first. What is still tied goes by
  /// id, so the order of the file does not matter. The others are new.
  static Map<String, T> _match<T extends Object>({
    required Iterable<List<T>> file,
    required Iterable<List<T>> local,
    required String Function(T) id,
    required List<Object Function(T)> alike,
  }) {
    final locals = [for (final items in local) ...items];
    final byId = {for (final item in locals) id(item): item};
    final known = <String, T>{};
    var left = <T>[];
    for (final item in file.expand((items) => items)) {
      if (byId[id(item)] case final same?) {
        known[id(item)] = same;
      } else {
        left.add(item);
      }
    }
    left.sort((a, b) => id(a).compareTo(id(b)));
    final used = {...known.keys};
    for (final key in alike) {
      if (left.isEmpty) break;
      final pool = _Pool(locals, key, (item) => used.contains(id(item)));
      final unmatched = <T>[];
      for (final item in left) {
        if (pool.take(key(item)) case final match?) {
          known[id(item)] = match;
          used.add(id(match));
        } else {
          unmatched.add(item);
        }
      }
      left = unmatched;
    }
    return known;
  }

  static ShulginRating _ratingIn(ShulginRating rating, String experienceId) =>
      rating.experienceId == experienceId
      ? rating
      : ShulginRating(
          id: rating.id,
          experienceId: experienceId,
          at: rating.at,
          option: rating.option,
        );

  static TimedNote _noteIn(TimedNote note, String experienceId) =>
      note.experienceId == experienceId
      ? note
      : TimedNote(
          id: note.id,
          experienceId: experienceId,
          at: note.at,
          text: note.text,
          colorArgb: note.colorArgb,
          showInTimeline: note.showInTimeline,
        );

  /// Adds [rating], or counts it when the device has it as [local].
  void _addRating(ShulginRating rating, ShulginRating? local) {
    const kind = ImportRecordKind.shulginRating;
    if (local == null) {
      ratings.add(rating);
      _merge._count(kind, _Outcome.inserted);
    } else {
      _merge._countSame(kind, same: local.id != rating.id || local == rating);
    }
  }

  /// Adds [note], or counts it when the device has it as [local].
  void _addNote(TimedNote note, TimedNote? local) {
    const kind = ImportRecordKind.timedNote;
    if (local == null) {
      timedNotes.add(note);
      _merge._count(kind, _Outcome.inserted);
    } else {
      _merge._countSame(
        kind,
        same: local.id == note.id
            ? local == note
            : local.colorArgb == note.colorArgb &&
                  local.showInTimeline == note.showInTimeline,
      );
    }
  }

  /// [ingestion] with the given fields, the others kept; [endAt] and
  /// [stomach] only where it has none.
  static Ingestion _with(
    Ingestion ingestion, {
    String? experienceId,
    String? substanceRef,
    String? customUnitId,
    DateTime? endAt,
    String? stomach,
  }) {
    final experience = experienceId ?? ingestion.experienceId;
    final substance = substanceRef ?? ingestion.substanceRef;
    final unit = customUnitId ?? ingestion.customUnitId;
    if (experience == ingestion.experienceId &&
        substance == ingestion.substanceRef &&
        unit == ingestion.customUnitId &&
        endAt == null &&
        stomach == null) {
      return ingestion;
    }
    return Ingestion(
      id: ingestion.id,
      experienceId: experience,
      substanceRef: substance,
      route: ingestion.route,
      units: ingestion.units,
      startAt: ingestion.startAt,
      zoneId: ingestion.zoneId,
      dose: ingestion.dose,
      isEstimate: ingestion.isEstimate,
      estimateDeviation: ingestion.estimateDeviation,
      endAt: ingestion.endAt ?? endAt,
      stomach: ingestion.stomach ?? stomach,
      consumerName: ingestion.consumerName,
      notes: ingestion.notes,
      isPlanned: ingestion.isPlanned,
      customUnitId: unit,
    );
  }
}
