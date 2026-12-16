// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/features/backup/domain/export_document.dart';
import 'package:zadrya/features/backup/domain/import_format.dart';
import 'package:zadrya/features/backup/domain/incoming_journal.dart';
import 'package:zadrya/features/journal/domain/models/experience.dart';
import 'package:zadrya/features/journal/domain/models/ingestion.dart';
import 'package:zadrya/features/journal/domain/models/ingestion_route.dart';

import '../detection_cases.dart';

/// The sort time of an imported experience, against detection_cases.json
/// (docs/adr/0048-import-detection-and-reading.md, The result).
void main() {
  DateTime at(Object? millis) =>
      DateTime.fromMillisecondsSinceEpoch(millis! as int, isUtc: true);
  String id(int n) => '01900000-0000-7000-8000-00000000000$n';

  for (final c in detectionCasesOf('sortAt')) {
    test(c['name']! as String, () {
      expect(c['source'], isNotEmpty);
      final ingestions = (c['ingestions']! as List<Object?>)
          .cast<Map<String, Object?>>();
      final record = ExportedExperience(
        Experience(
          id: id(0),
          createdAt: at(7000),
          sortAt: at(c['stored']),
          title: 'title',
          locationText: 'place',
          notes: 'notes',
          isFavorite: true,
        ),
        ingestions: [
          for (final (i, x) in ingestions.indexed)
            Ingestion(
              id: id(i + 1),
              experienceId: id(0),
              substanceRef: 'LSD',
              route: IngestionRoute.parse('oral'),
              units: 'µg',
              startAt: at(x['startAt']),
              zoneId: 'Europe/Madrid',
              isPlanned: x['isPlanned']! as bool,
            ),
        ],
      );
      final journal = IncomingJournal.fromDocument(
        ExportDocument(
          exportedAt: at(0),
          appVersion: '1.0.0',
          datasetVersion: '1.0.0',
          experiences: [record],
        ),
        format: ImportFormat.zadryaJson,
      );
      // Everything else is kept.
      expect(
        journal.experiences.single,
        ExportedExperience(
          Experience(
            id: id(0),
            createdAt: at(7000),
            sortAt: at(c['expect']),
            title: 'title',
            locationText: 'place',
            notes: 'notes',
            isFavorite: true,
          ),
          ingestions: record.ingestions,
        ),
      );
    });
  }
}
