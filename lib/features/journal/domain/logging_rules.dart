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

final _spaces = RegExp(r'\s+');

/// The companion name to store for [input], given the [known] names already
/// stored (ADR 0018, Dose totals: a name is normalized when it is entered).
///
/// White space is trimmed and every run of it becomes one space; a blank or
/// null name is the user ("me", null). A name equal to a known one ignoring
/// case and white space takes that stored spelling, the smallest one when
/// several match, so "alex " joins "Alex" instead of making a second person.
String? normalizeConsumerName(String? input, Iterable<String> known) {
  if (input == null) return null;
  final name = input.trim().replaceAll(_spaces, ' ');
  if (name.isEmpty) return null;
  final folded = name.toLowerCase();
  String? match;
  for (final stored in known) {
    if (stored.trim().replaceAll(_spaces, ' ').toLowerCase() != folded) {
      continue;
    }
    if (match == null || stored.compareTo(match) < 0) match = stored;
  }
  return match ?? name;
}
