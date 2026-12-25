// SPDX-License-Identifier: GPL-3.0-or-later

/// The reminders and alerts of docs/SPEC.md ("Reminders and alerts", UC-09),
/// one type per kind (docs/adr/0054-reminder-model-and-planner.md, Model).
library;

import 'package:meta/meta.dart';
import 'package:zadrya/features/journal/domain/models/checks.dart';

/// The kinds of `reminder.kind` in schema v1.
enum ReminderKind {
  /// Drink water, during an active experience.
  hydration,

  /// The supplement routine, at a time of day.
  supplement,

  /// The effects of a substance are estimated to be wearing off.
  redose,

  /// Many uses of a substance within a window of days.
  frequency,

  /// The time of a dose the user planned has come.
  planned;

  /// Whether it is an alert about a dose, at a time that another dose or an
  /// edit moves. An old one would be wrong, so it is cancelled as soon as the
  /// journal changes, before there is a new plan.
  bool get isDoseAlert => this == redose || this == planned;

  /// The kind stored as [name], or null.
  static ReminderKind? parse(String name) {
    for (final kind in values) {
      if (kind.name == name) return kind;
    }
    return null;
  }
}

/// A row of `reminder`: its kind, with the values that `schedule` (when it
/// fires) and `params` (about what) hold for that kind.
@immutable
sealed class Reminder {
  new({required this.id, required this.enabled}) {
    checkUuidV7(id, 'id');
  }

  /// The reminder of a stored row or an export record. Throws an
  /// [ArgumentError] naming the field when [id] is not a UUIDv7, a value is
  /// missing, of another type or out of range, or [schedule] or [params] has
  /// a key its [kind] does not know: nothing is guessed or dropped.
  factory fromJson({
    required String id,
    required ReminderKind kind,
    required bool enabled,
    required Map<String, Object?> schedule,
    required Map<String, Object?> params,
  }) {
    final reminder = switch (kind) {
      ReminderKind.hydration => HydrationReminder(
        id: id,
        enabled: enabled,
        everyMinutes: _value(schedule, 'everyMinutes'),
      ),
      ReminderKind.supplement => SupplementReminder(
        id: id,
        enabled: enabled,
        minuteOfDay: _value(schedule, 'minuteOfDay'),
        label: _value(params, 'label'),
      ),
      ReminderKind.redose => RedoseAlert(id: id, enabled: enabled),
      ReminderKind.frequency => FrequencyAlert(
        id: id,
        enabled: enabled,
        substanceRef: _value(params, 'substanceRef'),
        uses: _value(params, 'uses'),
        windowDays: _value(params, 'windowDays'),
      ),
      ReminderKind.planned => PlannedDoseReminder(id: id, enabled: enabled),
    };
    _checkKeys(schedule, reminder.schedule, 'schedule');
    _checkKeys(params, reminder.params, 'params');
    return reminder;
  }

  /// UUIDv7.
  final String id;

  /// Whether it fires; off until the user turns it on.
  final bool enabled;

  /// What it reminds of.
  ReminderKind get kind;

  /// When it fires, as the JSON object of `reminder.schedule`; empty when
  /// the journal decides.
  Map<String, Object?> get schedule => const {};

  /// What it is about, as the JSON object of `reminder.params`.
  Map<String, Object?> get params => const {};

  /// What only one enabled reminder may cover: the kind, and for a frequency
  /// alert its substance. Null for a supplement, of which there may be many.
  Object? get slot => (kind, null);

  /// This reminder switched on or off.
  Reminder withEnabled({required bool enabled});

  Object get _values;

  @override
  bool operator ==(Object other) =>
      other is Reminder &&
      other.kind == kind &&
      other.id == id &&
      other.enabled == enabled &&
      other._values == _values;

  @override
  int get hashCode => Object.hash(kind, id, enabled, _values);

  static T _value<T>(Map<String, Object?> json, String key) {
    final value = json[key];
    return value is T ? value : throw ArgumentError.value(value, key, 'not $T');
  }

  static void _checkKeys(
    Map<String, Object?> given,
    Map<String, Object?> known,
    String name,
  ) {
    if (!given.keys.every(known.containsKey)) {
      throw ArgumentError.value(given, name, 'an unknown key');
    }
  }
}

/// Drink water, every [everyMinutes] during an active experience.
final class HydrationReminder extends Reminder {
  /// Creates the reminder. Throws an [ArgumentError] when [everyMinutes] is
  /// not from [minMinutes] to [maxMinutes].
  new({
    required super.id,
    this.everyMinutes = defaultMinutes,
    super.enabled = false,
  }) {
    _checkRange(everyMinutes, minMinutes, maxMinutes, 'everyMinutes');
  }

  /// The shortest interval: drinking too much water is a risk of its own.
  static const minMinutes = 30;

  /// The longest interval.
  static const maxMinutes = 360;

  /// The interval offered first.
  static const defaultMinutes = 60;

  /// Whole minutes between two reminders.
  final int everyMinutes;

  @override
  ReminderKind get kind => ReminderKind.hydration;

  @override
  Map<String, Object?> get schedule => {'everyMinutes': everyMinutes};

  @override
  HydrationReminder withEnabled({required bool enabled}) =>
      HydrationReminder(id: id, enabled: enabled, everyMinutes: everyMinutes);

  @override
  Object get _values => everyMinutes;
}

/// The supplement routine: every day at [minuteOfDay], wall clock time.
final class SupplementReminder extends Reminder {
  /// Creates the reminder. Throws an [ArgumentError] when [minuteOfDay] is
  /// not from 0 to 1439.
  new({
    required super.id,
    required this.minuteOfDay,
    this.label = '',
    super.enabled = false,
  }) {
    _checkRange(minuteOfDay, 0, Duration.minutesPerDay - 1, 'minuteOfDay');
  }

  /// Minutes after midnight on the clock of the zone the device is in.
  final int minuteOfDay;

  /// What to take, in the user's words; may be empty.
  final String label;

  @override
  ReminderKind get kind => ReminderKind.supplement;

  @override
  Map<String, Object?> get schedule => {'minuteOfDay': minuteOfDay};

  @override
  Map<String, Object?> get params => {'label': label};

  @override
  Object? get slot => null;

  @override
  SupplementReminder withEnabled({required bool enabled}) => SupplementReminder(
    id: id,
    enabled: enabled,
    minuteOfDay: minuteOfDay,
    label: label,
  );

  @override
  Object get _values => (minuteOfDay, label);
}

/// Tells that the effects of a substance are estimated to be wearing off,
/// for every substance the user takes. It never says that taking more is
/// safe.
final class RedoseAlert extends Reminder {
  /// Creates the alert.
  new({required super.id, super.enabled = false});

  @override
  ReminderKind get kind => ReminderKind.redose;

  @override
  RedoseAlert withEnabled({required bool enabled}) =>
      RedoseAlert(id: id, enabled: enabled);

  @override
  Object get _values => ();
}

/// Tells that a use of [substanceRef] was at least the [uses]-th within
/// [windowDays].
final class FrequencyAlert extends Reminder {
  /// Creates the alert. Throws an [ArgumentError] when [substanceRef] is
  /// blank, [uses] is not from 1 to [maxUses] or [windowDays] not from 1 to
  /// [maxWindowDays].
  new({
    required super.id,
    required this.substanceRef,
    required this.uses,
    required this.windowDays,
    super.enabled = false,
  }) {
    checkNotBlank(substanceRef, 'substanceRef');
    _checkRange(uses, 1, maxUses, 'uses');
    _checkRange(windowDays, 1, maxWindowDays, 'windowDays');
  }

  /// The highest threshold.
  static const maxUses = 100;

  /// The longest window.
  static const maxWindowDays = 365;

  /// Canonical substance name from the dataset, or a custom substance id.
  final String substanceRef;

  /// The number of uses that alerts.
  final int uses;

  /// The window, in local dates, today included.
  final int windowDays;

  @override
  ReminderKind get kind => ReminderKind.frequency;

  @override
  Map<String, Object?> get params => {
    'substanceRef': substanceRef,
    'uses': uses,
    'windowDays': windowDays,
  };

  @override
  Object get slot => (kind, substanceRef);

  @override
  FrequencyAlert withEnabled({required bool enabled}) =>
      _with(substanceRef: substanceRef, enabled: enabled);

  /// This alert about [substanceRef], as an import that renames a custom
  /// substance needs it.
  FrequencyAlert withSubstance(String substanceRef) =>
      _with(substanceRef: substanceRef, enabled: enabled);

  FrequencyAlert _with({required String substanceRef, required bool enabled}) =>
      FrequencyAlert(
        id: id,
        enabled: enabled,
        substanceRef: substanceRef,
        uses: uses,
        windowDays: windowDays,
      );

  @override
  Object get _values => (substanceRef, uses, windowDays);
}

/// Tells that the time of a dose the user planned has come, for each planned
/// dose. It never says that it is time to take it, nor that it is safe.
final class PlannedDoseReminder extends Reminder {
  /// Creates the reminder.
  new({required super.id, super.enabled = false});

  @override
  ReminderKind get kind => ReminderKind.planned;

  @override
  PlannedDoseReminder withEnabled({required bool enabled}) =>
      PlannedDoseReminder(id: id, enabled: enabled);

  @override
  Object get _values => ();
}

void _checkRange(int value, int min, int max, String name) {
  if (value < min || value > max) {
    throw ArgumentError.value(value, name, 'not from $min to $max');
  }
}
