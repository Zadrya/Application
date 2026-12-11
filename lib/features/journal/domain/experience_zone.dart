// SPDX-License-Identifier: GPL-3.0-or-later

/// The zone an experience's clock times are shown in
/// (docs/adr/0034-experience-screen.md, Zones).
library;

import 'package:timezone/timezone.dart' as tz;
import 'package:zadrya/features/journal/domain/models/ingestion.dart';

/// The zone of the experience of [ingestions]: the zone of its first
/// ingestion that happened (by start, then identifier), or, when none that
/// happened has a known zone, of its first planned one; null when no
/// ingestion has a zone that can be trusted.
///
/// A zone is unknown when its ingestion is in [unknownZones] (the data layer
/// read the stored zone as UTC and reported it) or when the time zone
/// database cannot place it: such a zone is never shown as a fact. The time
/// zone database must be initialized.
String? experienceZoneId(
  Iterable<Ingestion> ingestions, {
  Set<String> unknownZones = const {},
}) {
  final known = [
    for (final ingestion in ingestions)
      if (!unknownZones.contains(ingestion.id) &&
          tz.timeZoneDatabase.locations.containsKey(ingestion.zoneId))
        ingestion,
  ];
  Ingestion? first(bool planned) {
    Ingestion? best;
    for (final ingestion in known.where((i) => i.isPlanned == planned)) {
      if (best == null) {
        best = ingestion;
        continue;
      }
      final byStart = ingestion.startAt.compareTo(best.startAt);
      if (byStart < 0 ||
          (byStart == 0 && ingestion.id.compareTo(best.id) < 0)) {
        best = ingestion;
      }
    }
    return best;
  }

  return (first(false) ?? first(true))?.zoneId;
}
