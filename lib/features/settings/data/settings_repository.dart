// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:meta/meta.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/core/database/read_errors.dart';
import 'package:zadrya/features/settings/domain/grouping_window_choices.dart'
    as window_rules;
import 'package:zadrya/features/surfaces/domain/live_display_record.dart';

/// How a time on the timeline is shown (docs/SPEC.md, "Timeline").
enum TimelineTimeMode {
  /// The clock time, such as 22:15.
  clock,

  /// The time since the first ingestion, such as +1 h 30.
  relative,
}

/// The view the Journal tab opens on (docs/SPEC.md, "Journal").
enum JournalView {
  /// The list of experiences.
  list,

  /// The monthly calendar.
  calendar,
}

/// The app's theme (docs/SPEC.md, "MVP functional scope": Settings, theme;
/// docs/adr/0029-settings-screen.md).
enum ThemePreference {
  /// The device's light or dark mode.
  system,

  /// Always light.
  light,

  /// Always dark.
  dark,
}

/// The app's language: the system one by default, with an override
/// (docs/SPEC.md, "Non-functional requirements", i18n).
enum LanguagePreference {
  /// The device language when it is English or Spanish, English otherwise.
  system,

  /// English.
  en,

  /// Spanish.
  es,
}

/// A preference stored in `setting` under [name], with its default and its
/// JSON form (docs/adr/0026-journal-data-layer.md, "Settings").
@immutable
// Not an enum: each key has its own value type, listed in [values].
final class SettingKey<T extends Object> {
  const new _(this.name, this.defaultValue, this._decode, this._encode);

  /// The window that groups a new ingestion into an experience, in whole
  /// minutes from 0 to 72 h; 12 h by default (docs/SPEC.md, "Confirmed
  /// defaults"). A change only affects new ingestions (ADR 0018).
  static const groupingWindow = SettingKey<Duration>._(
    'journal.groupingWindowMinutes',
    Duration(hours: 12),
    _decodeWindow,
    _encodeWindow,
  );

  /// Whether widgets, Live Activities and notifications hide substance
  /// names; off by default ("Substance names visible by default").
  static const hideSubstanceNames = SettingKey<bool>._(
    'privacy.hideSubstanceNames',
    false,
    _decodeBool,
    _identity,
  );

  /// How the timeline shows times; the clock by default.
  static const timelineTimeMode = SettingKey<TimelineTimeMode>._(
    'timeline.timeMode',
    TimelineTimeMode.clock,
    _decodeTimeMode,
    _encodeName,
  );

  /// The view the Journal tab opens on; the list by default.
  static const journalView = SettingKey<JournalView>._(
    'journal.view',
    JournalView.list,
    _decodeView,
    _encodeName,
  );

  /// The app's theme; the system's by default (ADR 0029).
  static const themePreference = SettingKey<ThemePreference>._(
    'appearance.themeMode',
    ThemePreference.system,
    _decodeTheme,
    _encodeName,
  );

  /// The app's language; the system's by default (ADR 0029).
  static const languagePreference = SettingKey<LanguagePreference>._(
    'appearance.language',
    LanguagePreference.system,
    _decodeLanguage,
    _encodeName,
  );

  /// Whether the app checks for a new substance dataset at start, at most
  /// every 7 days; off by default, and anything but a stored `true` reads
  /// as off (docs/adr/0046-dataset-update-flow.md).
  static const datasetUpdatesEnabled = SettingKey<bool>._(
    'dataset.updates.enabled',
    false,
    _decodeBool,
    _identity,
  );

  /// Whether the user wants the live display. Nothing is stored until the
  /// question is answered, and only a stored `true` shows one
  /// (docs/adr/0062-live-display.md, "The answer").
  static const liveDisplayWanted = SettingKey<bool>._(
    'liveDisplay.wanted',
    false,
    _decodeBool,
    _identity,
  );

  /// What the app remembers of the live display between two processes; no
  /// preference (docs/adr/0062-live-display.md, "What is remembered").
  static const liveDisplayRecord = SettingKey<LiveDisplayRecord>._(
    'liveDisplay.record',
    LiveDisplayRecord.empty,
    LiveDisplayRecord.fromJson,
    _encodeRecord,
  );

  /// The keys of this device alone, in declaration order: no export carries
  /// them, and no import changes them, not even a replace
  /// (docs/adr/0062-live-display.md, "Exports and imports").
  static const List<SettingKey<Object>> ofDevice = [
    liveDisplayWanted,
    liveDisplayRecord,
  ];

  /// Every other key, in declaration order: the preferences an export carries
  /// (docs/adr/0040-export-file-layout-and-versioning.md, The document).
  static const List<SettingKey<Object>> values = [
    groupingWindow,
    hideSubstanceNames,
    timelineTimeMode,
    journalView,
    themePreference,
    languagePreference,
    datasetUpdatesEnabled,
  ];

  /// The largest grouping window.
  static const Duration maxGroupingWindow = window_rules.maxGroupingWindow;

  /// The `setting.key`.
  final String name;

  /// The value when none, or an invalid one, is stored.
  final T defaultValue;

  final T? Function(Object? json) _decode;
  final Object? Function(T value) _encode;

  /// [stored], the JSON text of `setting.value`, as a value; null when it
  /// is not valid JSON of the expected shape.
  T? decode(String stored) {
    final Object? json;
    try {
      json = jsonDecode(stored);
    } on FormatException {
      return null;
    }
    return _decode(json);
  }

  /// [value] as JSON text. Throws an [ArgumentError] when [value] could not
  /// be read back.
  String encode(T value) {
    final text = jsonEncode(_encode(value));
    if (decode(text) != value) {
      throw ArgumentError.value(value, name, 'not a valid value');
    }
    return text;
  }

  static Duration? _decodeWindow(Object? json) {
    if (json is! int) return null;
    final window = Duration(minutes: json);
    return window_rules.isValidGroupingWindow(window) ? window : null;
  }

  static Object? _encodeWindow(Duration value) =>
      window_rules.isValidGroupingWindow(value) ? value.inMinutes : null;

  static bool? _decodeBool(Object? json) => json is bool ? json : null;

  static Object? _identity(Object value) => value;

  static Object? _encodeRecord(LiveDisplayRecord value) => value.toJson();

  static Object? _encodeName(Enum value) => value.name;

  static TimelineTimeMode? _decodeTimeMode(Object? json) =>
      _byName(TimelineTimeMode.values, json);

  static JournalView? _decodeView(Object? json) =>
      _byName(JournalView.values, json);

  static ThemePreference? _decodeTheme(Object? json) =>
      _byName(ThemePreference.values, json);

  static LanguagePreference? _decodeLanguage(Object? json) =>
      _byName(LanguagePreference.values, json);

  static E? _byName<E extends Enum>(List<E> values, Object? json) {
    for (final value in values) {
      if (value.name == json) return value;
    }
    return null;
  }
}

/// Where a setting's value came from.
enum SettingSource {
  /// A valid stored value.
  stored,

  /// Nothing stored: the default.
  absent,

  /// A stored value that could not be read: the default, until the next
  /// write replaces it.
  invalid,
}

/// A setting's value and where it came from.
@immutable
final class SettingRead<T extends Object> {
  /// Creates the result.
  const new(this.value, this.source);

  /// The value in use.
  final T value;

  /// Where it came from.
  final SettingSource source;

  @override
  bool operator ==(Object other) =>
      other is SettingRead<T> && other.value == value && other.source == source;

  @override
  int get hashCode => Object.hash(value, source);

  @override
  String toString() => 'SettingRead($value, ${source.name})';
}

/// The database failed while reading or writing a setting. Only the type of
/// the underlying error is kept: its message could quote a value.
final class SettingsStorageException implements Exception {
  /// Creates the exception.
  const new(this.errorType);

  /// The type of the underlying error, such as `SqliteException`.
  final String errorType;

  @override
  String toString() => 'SettingsStorageException($errorType)';
}

/// Reads and writes preferences in the `setting` table of the encrypted
/// database (docs/adr/0026-journal-data-layer.md, "Settings").
final class SettingsRepository {
  /// Creates the repository.
  const new(this._database);

  final AppDatabase _database;

  /// The value of [key] now.
  Future<SettingRead<T>> read<T extends Object>(SettingKey<T> key) =>
      _guard(() async => _readRow(key, await _query(key).getSingleOrNull()));

  /// The value of [key], and every change to it. A database error is a
  /// [SettingsStorageException] on the stream, not read again in a loop
  /// ([keepReadErrors]).
  Stream<SettingRead<T>> watch<T extends Object>(SettingKey<T> key) =>
      keepReadErrors(
        _database,
        _query(key).watchSingleOrNull(),
      ).map((row) => _readRow(key, row)).transform(_typedErrors());

  /// Stores [value] under [key]. Throws an [ArgumentError], and stores
  /// nothing, when [value] is not valid for [key], and a
  /// [SettingsStorageException] when the database fails.
  Future<void> write<T extends Object>(SettingKey<T> key, T value) {
    final text = key.encode(value);
    return _guard(() => _database.write(() => _put(key.name, text)));
  }

  /// Stores the answer about the live display, in one transaction. With
  /// [hideNames] substance names are hidden everywhere outside the app too;
  /// without it that setting is left as it is, so no answer ever shows a name
  /// (docs/adr/0062-live-display.md, "The answer").
  Future<void> writeLiveDisplayAnswer({
    required bool isWanted,
    required bool hideNames,
  }) => _guard(
    () => _database.write(() async {
      const wanted = SettingKey.liveDisplayWanted;
      const hidden = SettingKey.hideSubstanceNames;
      if (hideNames) await _put(hidden.name, hidden.encode(true));
      await _put(wanted.name, wanted.encode(isWanted));
    }),
  );

  Future<void> _put(String key, String text) => _database
      .into(_database.settings)
      .insertOnConflictUpdate(SettingsCompanion.insert(key: key, value: text));

  /// The grouping window to use for a new ingestion.
  Future<Duration> groupingWindow() async =>
      (await read(SettingKey.groupingWindow)).value;

  /// Runs [action], turning any exception into a [SettingsStorageException]
  /// that keeps only its type, as the journal's writes do.
  static Future<R> _guard<R>(Future<R> Function() action) async {
    try {
      return await action();
    } on Exception catch (error) {
      throw SettingsStorageException('${error.runtimeType}');
    }
  }

  static StreamTransformer<R, R> _typedErrors<R>() =>
      StreamTransformer.fromHandlers(
        handleError: (error, stackTrace, sink) => sink.addError(
          error is Exception
              ? SettingsStorageException('${error.runtimeType}')
              : error,
          stackTrace,
        ),
      );

  SimpleSelectStatement<$SettingsTable, SettingRow> _query(
    SettingKey<Object> key,
  ) =>
      _database.select(_database.settings)
        ..where((s) => s.key.equals(key.name));

  SettingRead<T> _readRow<T extends Object>(
    SettingKey<T> key,
    SettingRow? row,
  ) {
    if (row == null) return SettingRead(key.defaultValue, SettingSource.absent);
    final value = key.decode(row.value);
    return value == null
        ? SettingRead(key.defaultValue, SettingSource.invalid)
        : SettingRead(value, SettingSource.stored);
  }
}
