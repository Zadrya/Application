// SPDX-License-Identifier: GPL-3.0-or-later

/// Rules the logging use case applies before it stores an ingestion
/// (docs/adr/0026-journal-data-layer.md).
library;

import 'package:zadrya/features/journal/domain/models/checks.dart';
import 'package:zadrya/features/journal/domain/models/ingestion.dart';

/// Whether [ingestion] is a future time that is not planned, which UC-02
/// refuses ("future time (allowed only as planned)"): it is not planned and
/// its start, or the end of its time range, is after [now].
///
/// Exactly [now] is not the future. Throws an [ArgumentError] when [now] is
/// not whole UTC milliseconds.
bool isUnplannedFuture(Ingestion ingestion, DateTime now) {
  checkInstant(now, 'now');
  if (ingestion.isPlanned) return false;
  final end = ingestion.endAt ?? ingestion.startAt;
  return ingestion.startAt.isAfter(now) || end.isAfter(now);
}
