// SPDX-License-Identifier: GPL-3.0-or-later

/// The largest grouping window (docs/adr/0026-journal-data-layer.md,
/// "Settings").
const maxGroupingWindow = Duration(hours: 72);

/// Whether [window] may be stored as the grouping window: whole minutes from
/// zero to [maxGroupingWindow] (docs/adr/0026-journal-data-layer.md; zero
/// joins only overlapping ingestions, ADR 0018).
bool isValidGroupingWindow(Duration window) =>
    !window.isNegative &&
    window <= maxGroupingWindow &&
    window.inMicroseconds % Duration.microsecondsPerMinute == 0;

/// The windows the settings screen offers, shortest first, 12 h among them
/// (docs/adr/0029-settings-screen.md). Zero is not offered: it would make
/// almost every redose a new experience and split its dose totals.
const groupingWindowPresets = [
  Duration(hours: 1),
  Duration(hours: 2),
  Duration(hours: 3),
  Duration(hours: 4),
  Duration(hours: 6),
  Duration(hours: 8),
  Duration(hours: 12),
  Duration(hours: 16),
  Duration(hours: 24),
  Duration(hours: 36),
  Duration(hours: 48),
  Duration(hours: 72),
];

/// The choices to offer when [current] is the window in use: the presets,
/// plus [current] in its place when it is valid but not a preset (an
/// imported value), so it is shown as it is and never rounded.
List<Duration> groupingWindowOptions(Duration current) {
  if (!isValidGroupingWindow(current) ||
      groupingWindowPresets.contains(current)) {
    return groupingWindowPresets;
  }
  return [...groupingWindowPresets, current]..sort();
}
