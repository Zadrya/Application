// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/features/backup/domain/container_header.dart';
import 'package:zadrya/features/backup/domain/export_document_codec.dart';
import 'package:zadrya/features/backup/domain/import_format.dart';
import 'package:zadrya/features/backup/domain/password_attempts.dart';
import 'package:zadrya/features/backup/domain/pwj/pwj_reader.dart';

import '../detection_cases.dart';

/// The import's format detection and its refusals against
/// detection_cases.json (docs/adr/0048-import-detection-and-reading.md).
void main() {
  group('detection', () {
    for (final c in detectionCasesOf('detection')) {
      test(c['name']! as String, () {
        expect(c['source'], isNotEmpty);
        final view = switch (detectImportFormat(detectionBytesOf(c))) {
          DetectedContainer() => {'format': ImportFormat.zadryaEncrypted.name},
          DetectedJson(:final format) => {'format': format.name},
          NotDetected(:final refusal) => refusalView(refusal),
        };
        expect(view, c['detected']);
      });
    }
  });

  group('what the user is told', () {
    test('about each container refusal', () {
      expect(
        {
          for (final refusal in ContainerRefusal.values)
            refusal: ImportRefusal.container(refusal).kind,
        },
        {
          ContainerRefusal.notZadrya: ImportRefusalKind.unknownFormat,
          ContainerRefusal.truncated: ImportRefusalKind.damaged,
          ContainerRefusal.newerContainer: ImportRefusalKind.newerZadrya,
          ContainerRefusal.unsupportedHeader: ImportRefusalKind.damaged,
          ContainerRefusal.parametersOutOfRange: ImportRefusalKind.newerZadrya,
          ContainerRefusal.authenticationFailed:
              ImportRefusalKind.wrongPassword,
          ContainerRefusal.corruptPlaintext: ImportRefusalKind.damaged,
          ContainerRefusal.tooLarge: ImportRefusalKind.tooLarge,
        },
      );
    });

    test('about a Zadrya document: newer, else damaged', () {
      for (final refusal in ExportRefusal.values) {
        expect(
          ImportRefusal.document(ExportDocumentException(refusal)).kind,
          refusal == ExportRefusal.newerFormat
              ? ImportRefusalKind.newerZadrya
              : ImportRefusalKind.damaged,
        );
      }
    });

    test('about a PsychonautWiki Journal file: not one, else damaged', () {
      for (final refusal in PwjRefusal.values) {
        expect(
          ImportRefusal.pwj(PwjRefused(refusal)).kind,
          refusal == PwjRefusal.notPwjExport
              ? ImportRefusalKind.unknownFormat
              : ImportRefusalKind.damaged,
        );
      }
    });

    test('a refusal is a value and prints names and places only', () {
      const refusal = ImportRefusal(
        ImportRefusalKind.damaged,
        reason: 'wrongType',
        path: 'experiences',
      );
      expect(
        ImportRefusal.pwj(
          const PwjRefused(PwjRefusal.wrongType, 'experiences'),
        ),
        refusal,
      );
      expect(
        ImportRefusal.pwj(const PwjRefused(PwjRefusal.wrongType, 'experiences'))
            .hashCode,
        refusal.hashCode,
      );
      expect('$refusal', 'ImportRefusal(damaged, wrongType at experiences)');
      expect(
        '${const ImportRefusal(ImportRefusalKind.unreadable)}',
        'ImportRefusal(unreadable)',
      );
    });
  });

  test('a file takes three wrong passwords and no more', () {
    var attempts = const PasswordAttempts();
    for (final left in [2, 1, 0]) {
      expect(attempts.exhausted, isFalse);
      attempts = attempts.afterWrongPassword();
      expect(attempts.remaining, left);
    }
    expect(attempts.exhausted, isTrue);
    expect(attempts.afterWrongPassword, throwsStateError);
  });
}
