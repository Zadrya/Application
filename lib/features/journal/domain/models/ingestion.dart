// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:meta/meta.dart';
import 'package:zadrya/features/journal/domain/models/checks.dart';
import 'package:zadrya/features/journal/domain/models/ingestion_route.dart';

/// One ingestion of a substance, field for field the `ingestion` table of
/// schema v1 (lib/core/database/tables.dart).
@immutable
final class Ingestion {
  /// Creates an ingestion. Throws an [ArgumentError] naming the field when an
  /// identifier is not a UUIDv7, an instant is not whole UTC milliseconds,
  /// [endAt] is before [startAt], [dose] or [estimateDeviation] is negative
  /// or not finite, a deviation comes without [isEstimate] or without a
  /// [dose], [zoneId] is not an IANA identifier, or [substanceRef],
  /// [stomach] or [consumerName] is given but blank.
  new({
    required this.id,
    required this.experienceId,
    required this.substanceRef,
    required this.route,
    required this.units,
    required this.startAt,
    required this.zoneId,
    this.dose,
    this.isEstimate = false,
    this.estimateDeviation,
    this.endAt,
    this.stomach,
    this.consumerName,
    this.notes = '',
    this.isPlanned = false,
    this.customUnitId,
  }) {
    checkUuidV7(id, 'id');
    checkUuidV7(experienceId, 'experienceId');
    if (customUnitId case final unit?) checkUuidV7(unit, 'customUnitId');
    checkNotBlank(substanceRef, 'substanceRef');
    if (dose case final value?) checkNonNegative(value, 'dose');
    if (estimateDeviation case final deviation?) {
      if (!isEstimate || dose == null) {
        throw ArgumentError.value(
          deviation,
          'estimateDeviation',
          'a deviation needs an estimated dose',
        );
      }
      checkNonNegative(deviation, 'estimateDeviation');
    }
    checkInstant(startAt, 'startAt');
    if (endAt case final end?) {
      checkInstant(end, 'endAt');
      if (end.isBefore(startAt)) {
        throw ArgumentError.value(end, 'endAt', 'before startAt');
      }
    }
    checkZoneId(zoneId, 'zoneId');
    if (stomach case final value?) checkNotBlank(value, 'stomach');
    if (consumerName case final name?) checkNotBlank(name, 'consumerName');
  }

  /// UUIDv7.
  final String id;

  /// The experience it belongs to.
  final String experienceId;

  /// Canonical substance name from the dataset, or a custom substance id.
  final String substanceRef;

  /// Route of administration.
  final IngestionRoute route;

  /// The dose in [units], null when unknown.
  final double? dose;

  /// The unit of [dose].
  final String units;

  /// Whether [dose] is an estimate.
  final bool isEstimate;

  /// Standard deviation of an estimated [dose], in [units].
  final double? estimateDeviation;

  /// When the ingestion started, in UTC.
  final DateTime startAt;

  /// When a time-range ingestion ended, in UTC; null for a single instant.
  final DateTime? endAt;

  /// The IANA zone identifier at logging time, such as "Europe/Madrid".
  final String zoneId;

  /// Stomach fullness, null when not given.
  final String? stomach;

  /// A named companion, or null for the user.
  final String? consumerName;

  /// Free text notes.
  final String notes;

  /// An ingestion that has not happened yet: a planned redose (UC-04), or one
  /// logged at a future time (UC-02), which is allowed only as planned.
  final bool isPlanned;

  /// The custom unit the dose is counted in, if any.
  final String? customUnitId;

  @override
  bool operator ==(Object other) =>
      other is Ingestion &&
      other.id == id &&
      other.experienceId == experienceId &&
      other.substanceRef == substanceRef &&
      other.route == route &&
      other.dose == dose &&
      other.units == units &&
      other.isEstimate == isEstimate &&
      other.estimateDeviation == estimateDeviation &&
      other.startAt == startAt &&
      other.endAt == endAt &&
      other.zoneId == zoneId &&
      other.stomach == stomach &&
      other.consumerName == consumerName &&
      other.notes == notes &&
      other.isPlanned == isPlanned &&
      other.customUnitId == customUnitId;

  @override
  int get hashCode => Object.hash(
    id,
    experienceId,
    substanceRef,
    route,
    dose,
    units,
    isEstimate,
    estimateDeviation,
    startAt,
    endAt,
    zoneId,
    stomach,
    consumerName,
    notes,
    isPlanned,
    customUnitId,
  );
}
