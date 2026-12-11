// SPDX-License-Identifier: GPL-3.0-or-later

/// The source of the current time (docs/adr/0024-journal-data-layer.md).
///
/// [now] is UTC and whole milliseconds, the precision of the database and of
/// the domain's instant checks, so a value read from it can be stored as is.
abstract interface class Clock {
  /// The current instant, in UTC, truncated to whole milliseconds.
  DateTime now();
}

/// The device's clock.
final class SystemClock implements Clock {
  /// Creates the clock.
  const new();

  @override
  DateTime now() => truncateToMilliseconds(DateTime.now());
}

/// A clock that stays at one instant until it is set or advanced, for tests.
final class FixedClock implements Clock {
  /// Creates the clock at `current`, which is truncated to whole UTC
  /// milliseconds.
  new(DateTime current) : _current = truncateToMilliseconds(current);

  DateTime _current;

  @override
  DateTime now() => _current;

  /// Sets the time to [value], truncated to whole UTC milliseconds.
  void set(DateTime value) => _current = truncateToMilliseconds(value);

  /// Moves the time forward by [step].
  void advance(Duration step) => set(_current.add(step));
}

/// [value] in UTC, with no part below a millisecond.
DateTime truncateToMilliseconds(DateTime value) =>
    DateTime.fromMillisecondsSinceEpoch(
      value.millisecondsSinceEpoch,
      isUtc: true,
    );
