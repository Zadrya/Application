// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;
import 'package:zadrya/features/journal/domain/timeline/timeline_layout.dart';
import 'package:zadrya/features/journal/domain/timeline/timeline_ticks.dart';
import 'package:zadrya/features/journal/presentation/timeline/timeline_format.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

/// The formatter of docs/adr/0031-timeline-painter.md (Reading; Axis).
void main() {
  setUpAll(() async {
    tz_data.initializeTimeZones();
    await initializeDateFormatting('en');
  });

  final start = DateTime.utc(2026, 10, 24, 23, 30);
  final window = TimelineWindow(start, DateTime.utc(2026, 10, 25, 3, 30));
  TimelineFormat format(TimelineTimeMode mode) => TimelineFormat(
    l10n: lookupAppLocalizations(const Locale('en')),
    locale: 'en',
    mode: mode,
    zone: tz.getLocation('Europe/Madrid'),
    origin: start,
    window: window,
  );

  test('a percentage above zero never reads 0 %', () {
    final f = format(TimelineTimeMode.clock);
    expect(f.percent(0), '0 %');
    expect(f.percent(0.3), '<1 %');
    expect(f.percent(0.5), '1 %');
    expect(f.percent(43.6), '44 %');
  });

  test('a small dose never reads 0', () {
    final f = format(TimelineTimeMode.clock);
    expect(f.dose(0, 'mg'), '0 mg');
    expect(f.dose(0.0042, 'mg'), '0.0042 mg');
    expect(f.dose(0.333333, 'g'), '0.33 g');
    expect(f.dose(33.333, 'mg'), '33.3 mg');
    expect(f.dose(150, 'µg'), '150 µg');
  });

  test('UTC offsets with their sign and minutes', () {
    final f = format(TimelineTimeMode.clock);
    expect(f.utcOffset(const Duration(hours: 2)), 'UTC+2');
    expect(f.utcOffset(const Duration(hours: 5, minutes: 30)), 'UTC+5:30');
    expect(f.utcOffset(const Duration(hours: -3, minutes: -30)), 'UTC-3:30');
    expect(f.utcOffset(Duration.zero), 'UTC+0');
  });

  test('the repeated hour of a fall-back change carries the offset', () {
    final f = format(TimelineTimeMode.clock);
    final ticks = timelineTicks(
      window,
      mode: TimelineTimeMode.clock,
      zone: tz.getLocation('Europe/Madrid'),
      origin: start,
      step: 60,
    );
    expect(
      [for (final t in ticks.ticks) f.tick(t, ticks.step)],
      ['2:00 AM (UTC+2)', '2:00 AM (UTC+1)', '3:00 AM', '4:00 AM'],
    );
  });

  test('relative time from the first ingestion', () {
    final f = format(TimelineTimeMode.relative);
    expect(f.relative(Duration.zero), '0 min');
    expect(f.relative(const Duration(minutes: 90)), '+1 h 30 min');
    expect(f.relative(const Duration(hours: -2)), '−2 h');
    expect(f.instant(start.add(const Duration(minutes: 45))), '+45 min');
  });
}
