// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;
import 'package:zadrya/features/dataset/domain/models/substance_dataset.dart';
import 'package:zadrya/features/journal/domain/models/custom_unit.dart';
import 'package:zadrya/features/journal/domain/models/ingestion.dart';
import 'package:zadrya/features/journal/domain/models/ingestion_route.dart';
import 'package:zadrya/features/journal/domain/timeline/timeline_layout.dart';
import 'package:zadrya/features/journal/domain/timeline/timeline_series.dart';
import 'package:zadrya/features/journal/domain/timeline/timeline_ticks.dart';
import 'package:zadrya/features/substances/domain/curve/intensity_curve.dart';

/// The reference cases (test/fixtures/README.md).
final Map<String, Object?> fixture = jsonDecode(
  File('test/fixtures/journal/timeline.json').readAsStringSync(),
) as Map<String, Object?>;

final origin = DateTime.utc(2026, 12, 1, 20);

DateTime at(num minutes) =>
    origin.add(Duration(milliseconds: (minutes * 60000).round()));

double minutesOf(DateTime instant) =>
    instant.difference(origin).inMilliseconds / 60000;

/// The identifier of the custom unit called [name] in a case.
String unitId(String name) {
  final hex = [
    for (final c in name.codeUnits.take(6)) c.toRadixString(16).padLeft(2, '0'),
  ].join();
  return '019ad2a0-0000-7000-8000-${hex.padRight(12, '0')}';
}

Ingestion ingestionOf(int index, Map<String, Object?> json) => Ingestion(
  id: '019ad2a0-0000-7000-8000-${(index + 1).toString().padLeft(12, '0')}',
  experienceId: '019ad2a0-0000-7000-8000-0000000000e1',
  substanceRef: json['substance'] as String? ?? 'A',
  route: IngestionRoute.parse(json['route'] as String? ?? 'oral'),
  dose: (json['dose'] as num?)?.toDouble(),
  units: json['units'] as String? ?? 'mg',
  isEstimate: json['estimate'] as bool? ?? false,
  estimateDeviation: (json['deviation'] as num?)?.toDouble(),
  startAt: at(json['at']! as num),
  endAt: json['end'] == null ? null : at(json['end']! as num),
  zoneId: 'Europe/Madrid',
  consumerName: json['consumer'] as String?,
  isPlanned: json['planned'] as bool? ?? false,
  customUnitId: switch (json['customUnit']) {
    final String name => unitId(name),
    _ => null,
  },
);

List<Ingestion> ingestionsOf(Map<String, Object?> entry) => [
  for (final (i, raw) in (entry['ingestions']! as List<Object?>).indexed)
    if (raw case final Map<String, Object?> json) ingestionOf(i, json),
];

/// The case's custom units, by identifier.
Map<String, CustomUnit> customUnitsOf(Map<String, Object?> entry) => {
  for (final MapEntry(key: name, value: raw)
      in ((entry['customUnits'] as Map<String, Object?>?) ?? const {}).entries)
    if (raw case final Map<String, Object?> json)
      unitId(name): CustomUnit(
        id: unitId(name),
        substanceRef: json['substance'] as String? ?? 'A',
        name: name,
        unit: name,
        createdAt: origin,
        dosePerUnit: (json['dosePerUnit'] as num?)?.toDouble(),
        isEstimate: json['isEstimate'] as bool? ?? false,
      ),
};

/// The case's custom unit base unit of a substance: 'mg' unless given.
String? baseUnitIn(Map<String, Object?> entry, String substance) {
  final units = (entry['baseUnits'] as Map<String, Object?>?) ?? const {};
  return units.containsKey(substance) ? units[substance] as String? : 'mg';
}

List<TimelineSeries> seriesOf(Map<String, Object?> entry) {
  final routes = fixture['routes']! as Map<String, Object?>;
  final names = (entry['roas'] as Map<String, Object?>?) ?? const {};
  return buildTimelineSeries(
    ingestionsOf(entry),
    (substance, route) {
      final name = names.containsKey(substance) ? names[substance] : 'base';
      if (name == null) return null;
      final roa = Roa.fromJson(routes[name as String]);
      return route == DatasetRoute(roa.route) ? roa : null;
    },
    customUnits: customUnitsOf(entry),
    baseUnitOf: (substance) => baseUnitIn(entry, substance),
  );
}

Iterable<Map<String, Object?>> casesOf(String section) =>
    (fixture[section]! as List<Object?>).cast<Map<String, Object?>>();

String testName(Map<String, Object?> entry) =>
    '${entry['name']} (${entry['source']})';

String? describe(SubstanceTimeline? timeline) => switch (timeline) {
  null => null,
  IntensityCurve() => 'curve',
  MissingDurationData(:final reason) => 'missing:${reason.name}',
};

void main() {
  setUpAll(tz_data.initializeTimeZones);

  group('buildTimelineSeries', () {
    for (final entry in casesOf('series')) {
      test(testName(entry), () {
        final input = ingestionsOf(entry);
        final series = seriesOf(entry);
        List<int>? indices(SubstanceTimeline? t) => t?.ingestions
            .map((i) => input.indexWhere((j) => j.id == i.id))
            .toList();
        expect([
          for (final s in series)
            {
              'consumer': ?s.consumerName,
              'substance': s.substanceRef,
              'route': s.route.name,
              'actual': describe(s.actual),
              'actualIngestions': indices(s.actual),
              'withPlanned': describe(s.withPlanned),
              'withPlannedIngestions': indices(s.withPlanned),
            },
        ], entry['expect']);
      });
    }

    test('a series needs at least one timeline', () {
      expect(
        () => TimelineSeries(
          substanceRef: 'A',
          route: const DatasetRoute(AdministrationRoute.oral),
          actual: null,
          withPlanned: null,
        ),
        throwsArgumentError,
      );
    });
  });

  group('timelineWindow', () {
    for (final entry in casesOf('window')) {
      test(testName(entry), () {
        final window = timelineWindow(
          seriesOf(entry),
          now: at(entry['now']! as num),
          notes: [
            for (final note in (entry['notes'] as List<Object?>?) ?? const [])
              at(note! as num),
          ],
        );
        final expected = entry['expect'] as Map<String, Object?>?;
        if (expected == null) {
          expect(window, isNull);
        } else {
          expect(
            window,
            TimelineWindow(
              at(expected['start']! as num),
              at(expected['end']! as num),
            ),
          );
        }
      });
    }

    test('fractions and instants are inverse', () {
      final window = TimelineWindow(at(0), at(240));
      expect(window.minutes, 240);
      expect(window.fractionOf(at(60)), 0.25);
      expect(window.instantAt(0.25), at(60));
      expect(window.contains(at(240)), isTrue);
      expect(window.contains(at(241)), isFalse);
      expect(window.contains(at(-1)), isFalse);
      expect(window.hashCode, TimelineWindow(at(0), at(240)).hashCode);
      expect(() => TimelineWindow(at(0), at(0)), throwsArgumentError);
    });
  });

  group('timelineTop', () {
    for (final entry in casesOf('top')) {
      test(testName(entry), () {
        expect(
          timelineTop(seriesOf(entry)),
          closeTo(entry['expect']! as num, 1e-9),
        );
      });
    }
  });

  group('curvePeak', () {
    for (final entry in casesOf('peak')) {
      test(testName(entry), () {
        final curve = seriesOf(entry).single.actual! as IntensityCurve;
        final peak = curvePeak(curve);
        final expected = entry['expect']! as Map<String, Object?>;
        expect(minutesOf(peak.from), closeTo(expected['from']! as num, 1e-6));
        expect(minutesOf(peak.to), closeTo(expected['to']! as num, 1e-6));
        if (expected['height'] case final num height) {
          expect(peak.height, closeTo(height, 1e-9));
        }
      });
    }
  });

  group('readSeries', () {
    void expectValue(CurveValue? value, Object? expected, double tolerance) {
      if (expected == null) {
        expect(value, isNull);
        return;
      }
      expect(value, isNotNull);
      final fields = expected as Map<String, Object?>;
      final actual = <String, Object?>{
        'percent': value!.percentOfPeak,
        'lowestPercent': value.lowestPercent,
        'highestPercent': value.highestPercent,
        'equivalentDose': value.equivalentDose,
        'units': value.units,
        'beyondDrawnCurve': value.beyondDrawnCurve,
        'isEndKnown': value.isEndKnown,
        'undrawnUntil': value.undrawnUntil == null
            ? null
            : minutesOf(value.undrawnUntil!),
      };
      for (final MapEntry(:key, value: want) in fields.entries) {
        final got = actual[key];
        if (want is num && got is num) {
          expect(got, closeTo(want, tolerance), reason: key);
        } else {
          expect(got, want, reason: key);
        }
      }
    }

    for (final entry in casesOf('reading')) {
      test(testName(entry), () {
        final reading = readSeries(
          seriesOf(entry).single,
          at(entry['at']! as num),
        );
        final expected = entry['expect']! as Map<String, Object?>;
        final tolerance = (entry['tolerance'] as num? ?? 1e-9).toDouble();
        if (expected['missing'] case final String reason) {
          expect(reading.missing?.name, reason);
          expect(reading.actual, isNull);
          expect(reading.planned, isNull);
          return;
        }
        expect(reading.missing, isNull);
        expectValue(reading.actual, expected['actual'], tolerance);
        expectValue(reading.planned, expected['planned'], tolerance);
      });
    }
  });

  group('timelineDose', () {
    for (final entry in casesOf('customUnitDoses')) {
      test(testName(entry), () {
        final ingestion = ingestionOf(
          0,
          entry['ingestion']! as Map<String, Object?>,
        );
        final read = timelineDose(
          ingestion,
          unit: customUnitsOf(entry)[ingestion.customUnitId],
          baseUnit: baseUnitIn(entry, ingestion.substanceRef),
        );
        final expected = entry['expect']! as Map<String, Object?>;
        expect(read.dose, (expected['dose'] as num?)?.toDouble());
        expect(read.units, expected['units']);
        expect(read.isEstimate, expected['estimate']);
        expect(
          read.estimateDeviation,
          (expected['deviation'] as num?)?.toDouble(),
        );
        expect(read.customUnitId != null, expected['customUnit']);
        // Everything else is the ingestion's own.
        expect(read.id, ingestion.id);
        expect(read.startAt, ingestion.startAt);
        expect(read.isPlanned, ingestion.isPlanned);
        expect(read.consumerName, ingestion.consumerName);
      });
    }
  });

  group('undrawnSpans', () {
    for (final entry in casesOf('undrawn')) {
      test(testName(entry), () {
        final series = seriesOf(entry).single;
        final curve = (series.withPlanned ?? series.actual)! as IntensityCurve;
        expect([
          for (final span in undrawnSpans(curve))
            [
              minutesOf(span.from),
              minutesOf(span.to),
              if (span.planned) 'planned',
            ],
        ], entry['expect']);
      });
    }
  });

  group('timelineTicks', () {
    for (final entry in casesOf('ticks')) {
      test(testName(entry), () {
        final window = entry['window']! as List<Object?>;
        final start = DateTime.parse(window[0]! as String);
        final tickOrigin = DateTime.parse(entry['origin']! as String);
        final zone = tz.getLocation(entry['zone']! as String);
        final mode = TimelineTimeMode.values.byName(entry['mode']! as String);
        TimelineTicks build() => timelineTicks(
          TimelineWindow(start, DateTime.parse(window[1]! as String)),
          mode: mode,
          zone: zone,
          origin: tickOrigin,
          maxTicks: entry['maxTicks'] as int? ?? 1,
          step: entry['step'] as int?,
        );
        final expected = entry['expect']! as Map<String, Object?>;
        if (expected['error'] case final String name) {
          expect(
            build,
            throwsA(isA<ArgumentError>().having((e) => e.name, 'name', name)),
          );
          return;
        }
        final result = build();
        expect(result.step, expected['step']);
        if (expected.containsKey('gap')) {
          expect(result.smallestGap?.inMinutes, expected['gap']);
        }
        String two(int n) => n.toString().padLeft(2, '0');
        expect([
          for (final tick in result.ticks)
            if (mode == TimelineTimeMode.relative)
              tick.sinceOrigin.inMinutes
            else
              [
                tick.at.toIso8601String().replaceFirst('.000', ''),
                '${two(tick.local.hour)}:${two(tick.local.minute)}',
                if (tick.repeated) 'repeated',
              ],
        ], expected['ticks']);
        for (final tick in result.ticks) {
          expect(tick.at.isUtc, isTrue);
          expect(tick.sinceOrigin, tick.at.difference(tickOrigin));
        }
      });
    }
  });
}
