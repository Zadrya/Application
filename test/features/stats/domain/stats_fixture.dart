// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:zadrya/features/journal/domain/models/ingestion.dart';
import 'package:zadrya/features/journal/domain/models/ingestion_route.dart';
import 'package:zadrya/features/stats/domain/stats_period.dart';
import 'package:zadrya/features/stats/domain/substance_stats.dart';

// Helpers that read the stats reference cases (test/fixtures/stats/).

/// A civil date written as `YYYY-MM-DD`, as midnight UTC.
DateTime date(Object? value) => DateTime.parse('${value! as String}T00:00:00Z');

/// The UUIDv7 a fixture number stands for.
String fixtureId(int number) =>
    '019ad2a0-0000-7000-8000-${number.toString().padLeft(12, '0')}';

/// The period a fixture case describes.
StatsPeriod periodFrom(Map<String, Object?> json) => switch (json['kind']) {
  'last30Days' => StatsPeriod.last30Days(today: date(json['today'])),
  'last26Weeks' => StatsPeriod.last26Weeks(
    today: date(json['today']),
    firstWeekday: json['firstWeekday']! as int,
  ),
  'last12Months' => StatsPeriod.last12Months(today: date(json['today'])),
  'calendarYear' => StatsPeriod.calendarYear(json['year']! as int),
  final kind => throw FormatException('unknown period kind $kind'),
};

/// The ingestions of a fixture case, and a [LocalDateOf] that returns the
/// `localDate` written next to each, standing in for the calendar's rule.
({List<Ingestion> ingestions, LocalDateOf localDateOf}) ingestionsFrom(
  Object? json,
) {
  final dates = <String, DateTime>{};
  final ingestions = [
    for (final raw in json! as List<Object?>)
      _ingestion(raw! as Map<String, Object?>, dates),
  ];
  return (
    ingestions: ingestions,
    localDateOf: (Ingestion ingestion) => dates[ingestion.id]!,
  );
}

Ingestion _ingestion(Map<String, Object?> json, Map<String, DateTime> dates) {
  final ingestion = Ingestion(
    id: fixtureId(json['id']! as int),
    experienceId: fixtureId(1000 + (json['experience'] as int? ?? 1)),
    substanceRef: json['substance']! as String,
    route: IngestionRoute.parse('oral'),
    dose: (json['dose'] as num?)?.toDouble(),
    units: json['units'] as String? ?? 'mg',
    isEstimate: json['estimate'] as bool? ?? false,
    estimateDeviation: (json['deviation'] as num?)?.toDouble(),
    startAt: DateTime.parse(json['startAt']! as String),
    zoneId: json['zoneId'] as String? ?? 'Europe/Madrid',
    isPlanned: json['planned'] as bool? ?? false,
    consumerName: json['consumer'] as String?,
    customUnitId: json['customUnit'] == null
        ? null
        : fixtureId(json['customUnit']! as int),
  );
  dates[ingestion.id] = date(json['localDate']);
  return ingestion;
}
