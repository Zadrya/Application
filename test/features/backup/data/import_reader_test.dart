// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/features/backup/data/import_reader.dart';
import 'package:zadrya/features/backup/data/zadrya_container.dart';
import 'package:zadrya/features/backup/domain/container_header.dart';
import 'package:zadrya/features/backup/domain/export_document.dart';
import 'package:zadrya/features/backup/domain/import_format.dart';
import 'package:zadrya/features/backup/domain/incoming_journal.dart';
import 'package:zadrya/features/backup/domain/pwj/pwj_mapping.dart';
import 'package:zadrya/features/dataset/domain/json_schema.dart';
import 'package:zadrya/features/dataset/domain/strict_json.dart';

import '../detection_cases.dart';

/// Reading picked files (docs/adr/0048-import-detection-and-reading.md)
/// against detection_cases.json, and what the cases cannot hold: sizes,
/// storage errors, the common result and the other isolate.
void main() {
  final schema = JsonSchema.fromJson(
    parseStrictJson(
      File('docs/export/zadrya-export-v1.schema.json').readAsBytesSync(),
    ),
  );
  // In this isolate, so the coverage sees it; the last group runs the
  // default, Isolate.run.
  Future<R> inline<R>(FutureOr<R> Function() computation) async =>
      await computation();
  ImportReader inlineReader() => ImportReader(
    schema: schema,
    container: ZadryaContainer(run: inline),
    run: inline,
  );

  PwjImportContext context([PwjCatalog catalog = const _Catalog()]) =>
      PwjImportContext(
        zoneId: 'Europe/Madrid',
        importedAt: DateTime.utc(2026, 12, 12),
        catalog: catalog,
      );
  ImportFile fileOf(Uint8List bytes) =>
      ImportFile(length: () async => bytes.length, read: () async => bytes);
  Future<ImportOpening> open(Uint8List bytes) =>
      inlineReader().open(fileOf(bytes), pwj: context());
  Future<EncryptedImport> openContainer(String name) async =>
      (await open(containerNamed(name)) as ImportNeedsPassword).file;
  Uint8List pwjFile(String name) =>
      File('test/fixtures/backup/pwj/$name').readAsBytesSync();

  Map<String, Object?> viewResult(ImportResult result) => switch (result) {
    ImportRead(:final journal) => {'experiences': journal.experiences.length},
    ImportRefused(:final refusal) => refusalView(refusal),
  };

  group('detected files', () {
    for (final c in detectionCasesOf('detection')) {
      test(c['name']! as String, () async {
        final view = switch (await open(detectionBytesOf(c))) {
          ImportNeedsPassword(:final file) => {
            'needsPassword': file.attemptsLeft == 3,
          },
          final ImportResult result => viewResult(result),
        };
        expect(view, c['opened'] ?? c['detected']);
      });
    }
  });

  group('password attempts', () {
    for (final c in detectionCasesOf('attempts')) {
      test(c['name']! as String, () async {
        expect(c['source'], isNotEmpty);
        final file = await openContainer(c['container']! as String);
        final views = <Map<String, Object?>>[];
        var finished = false;
        for (final password in (c['passwords']! as List).cast<String>()) {
          final outcome = await file.tryPassword(password);
          finished = outcome is ImportResult;
          views.add(switch (outcome) {
            ImportWrongPassword(:final attemptsLeft) => {
              'wrongPassword': attemptsLeft,
            },
            final ImportResult result => viewResult(result),
          });
        }
        expect(views, c['expect']);
        expect(file.attemptsLeft, c['attemptsLeft']);
        if (finished) {
          await expectLater(file.tryPassword('again'), throwsStateError);
        }
      });
    }

    test('a second attempt while one runs uses none', () async {
      final file = await openContainer(
        'the export parameters, an ASCII password',
      );
      final running = file.tryPassword('not the password');
      await expectLater(file.tryPassword('not the password'), throwsStateError);
      expect(await running, isA<ImportWrongPassword>());
      expect(file.attemptsLeft, 2);
    });

    test('a failure that is not a refusal uses none', () async {
      var fail = true;
      final reader = ImportReader(
        schema: schema,
        container: ZadryaContainer(
          run: <R>(computation) async {
            if (fail) throw StateError('no isolate');
            return await computation();
          },
        ),
        run: inline,
      );
      final opening = await reader.open(
        fileOf(containerNamed('the export parameters, an ASCII password')),
        pwj: context(),
      );
      final file = (opening as ImportNeedsPassword).file;
      await expectLater(
        file.tryPassword('correct horse battery'),
        throwsStateError,
      );
      expect(file.attemptsLeft, 3);
      fail = false;
      expect(
        await file.tryPassword('correct horse battery'),
        isA<ImportRead>(),
      );
    });
  });

  group('running out of memory is never a damaged file', () {
    const outOfMemory = ImportRefusal(ImportRefusalKind.outOfMemory);
    Matcher refused(ImportRefusal refusal) =>
        isA<ImportRefused>().having((r) => r.refusal, 'refusal', refusal);

    test('while the file is loaded', () async {
      final opening = await inlineReader().open(
        ImportFile(
          length: () async => 2,
          read: () async => throw const OutOfMemoryError(),
        ),
        pwj: context(),
      );
      expect(opening, refused(outOfMemory));
    });

    for (final (name, reader) in [
      ('in this isolate', inlineReader),
      ('in another isolate', () => ImportReader(schema: schema)),
    ]) {
      test('while its records are read, $name', () async {
        final opening = await reader().open(
          fileOf(pwjFile('concert-night.json')),
          pwj: context(const _OutOfMemoryCatalog()),
        );
        expect(opening, refused(outOfMemory));
      });
    }

    for (final (name, container) in [
      (
        'while the key is derived',
        (bool Function() fail) => ZadryaContainer(
          run: <R>(computation) async {
            if (fail()) throw const OutOfMemoryError();
            return await computation();
          },
        ),
      ),
      (
        'after the password was found right',
        (bool Function() fail) => ZadryaContainer(
          run: inline,
          decompress: (plaintext) => fail()
              ? throw const OutOfMemoryError()
              : decompressMember(plaintext),
        ),
      ),
    ]) {
      test(
        '$name: no attempt is used and the password can be tried again',
        () async {
          var fail = true;
          final opening =
              await ImportReader(
                schema: schema,
                container: container(() => fail),
                run: inline,
              ).open(
                fileOf(
                  containerNamed('the export parameters, an ASCII password'),
                ),
                pwj: context(),
              );
          final file = (opening as ImportNeedsPassword).file;
          expect(
            await file.tryPassword('correct horse battery'),
            refused(outOfMemory),
          );
          expect(file.attemptsLeft, 3);
          fail = false;
          expect(
            await file.tryPassword('correct horse battery'),
            isA<ImportRead>(),
          );
        },
      );
    }
  });

  group('size and storage', () {
    Future<ImportRefusal> refusalOf(ImportFile file) async =>
        (await inlineReader().open(
          file,
          pwj: context(),
        ) as ImportRefused).refusal;

    test('a file over 50 MB is refused without reading it', () async {
      final refusal = await refusalOf(
        ImportFile(
          length: () async => maxContainerFileLength + 1,
          read: () => fail('the file was read'),
        ),
      );
      expect(refusal, const ImportRefusal(ImportRefusalKind.tooLarge));
    });

    test('a file of exactly 50 MB is read', () async {
      final refusal = await refusalOf(
        fileOf(Uint8List(maxContainerFileLength)),
      );
      expect(refusal.kind, ImportRefusalKind.unknownFormat);
    });

    test('a file larger than the size it gave is refused', () async {
      final refusal = await refusalOf(
        ImportFile(
          length: () async => 2,
          read: () async => Uint8List(maxContainerFileLength + 1),
        ),
      );
      expect(refusal.kind, ImportRefusalKind.tooLarge);
    });

    test('a file on disk over the cap is read one byte past it', () async {
      final directory = Directory.systemTemp.createTempSync('import_reader');
      addTearDown(() => directory.deleteSync(recursive: true));
      final path = '${directory.path}/large';
      File(path).openSync(mode: FileMode.write)
        ..truncateSync(maxContainerFileLength + 4096)
        ..closeSync();
      final file = ImportFile.atPath(path);
      expect(await file.length(), maxContainerFileLength + 4096);
      // What bounds a file that grew after its size was asked.
      expect(await file.read(), hasLength(maxContainerFileLength + 1));
      final grown = ImportFile(length: () async => 2, read: file.read);
      for (final source in [file, grown]) {
        expect((await refusalOf(source)).kind, ImportRefusalKind.tooLarge);
      }
    });

    test('a file on disk is read, and a missing one is unreadable', () async {
      final directory = Directory.systemTemp.createTempSync('import_reader');
      addTearDown(() => directory.deleteSync(recursive: true));
      final path = '${directory.path}/any name';
      const unreadable = ImportRefusal(ImportRefusalKind.unreadable);
      expect(await refusalOf(ImportFile.atPath(path)), unreadable);

      File(path).writeAsStringSync('{}');
      expect(
        await inlineReader().open(ImportFile.atPath(path), pwj: context()),
        isA<ImportRead>(),
      );

      expect(
        await refusalOf(
          ImportFile(
            length: () async => 2,
            read: () async => throw FileSystemException('gone', path),
          ),
        ),
        unreadable,
      );
    });
  });

  group('the common result', () {
    IncomingJournal journalOf(Object outcome) =>
        (outcome as ImportRead).journal;

    test('a Zadrya JSON keeps everything the document has', () async {
      final bytes = File('test/fixtures/backup/samples/valid/every-table.json')
          .readAsBytesSync();
      final json = parseStrictJson(bytes)! as Map<String, Object?>;
      final journal = journalOf(await open(bytes));
      expect(journal.format, ImportFormat.zadryaJson);
      int count(String key) => (json[key]! as List<Object?>).length;
      expect(journal.experiences, hasLength(count('experiences')));
      expect(journal.customSubstances, hasLength(count('customSubstances')));
      expect(journal.customUnits, hasLength(count('customUnits')));
      expect(journal.substanceColors, hasLength(count('substanceColors')));
      expect(journal.reminders, hasLength(count('reminders')));
      expect(jsonEquals(journal.settings, json['settings']), isTrue);
      expect(journal.exportedAt!.millisecondsSinceEpoch, json['exportedAt']);
      expect(journal.appVersion, json['appVersion']);
      expect(journal.datasetVersion, json['datasetVersion']);
      expect(journal.noteAdditions, isEmpty);
      expect(journal.issues, isEmpty);
    });

    test('an encrypted file says it was one', () async {
      final file = await openContainer(
        'the export parameters, an ASCII password',
      );
      final journal = journalOf(
        await file.tryPassword('correct horse battery'),
      );
      expect(journal.format, ImportFormat.zadryaEncrypted);
      expect(journal.settings, isNotNull);
    });

    test('a PsychonautWiki Journal file has no settings, reminders or '
        'versions, rather than empty ones', () async {
      final journal = journalOf(await open(pwjFile('locations.json')));
      expect(journal.format, ImportFormat.pwjJson);
      expect(journal.experiences, isNotEmpty);
      expect(journal.noteAdditions, isNotEmpty);
      expect(journal.issues, isNotEmpty);
      expect(journal.settings, isNull);
      expect(journal.reminders, isNull);
      expect(journal.exportedAt, isNull);
      expect(journal.appVersion, isNull);
      expect(journal.datasetVersion, isNull);
    });
  });

  group('whole numbers written as decimals', () {
    Uint8List document({String settings = '{}'}) => utf8.encode(
      '{"formatVersion":1.0,"exportedAt":1765000000000.0,'
      '"appVersion":"1.0.0","datasetVersion":"1.0.0","experiences":[],'
      '"customSubstances":[],"customUnits":[],"substanceColors":'
      '[{"substanceRef":"LSD","colorArgb":4278190335.0}],'
      '"reminders":[],"settings":$settings}',
    );

    test('reach the journal as integers, the settings too', () async {
      final result = await open(
        document(settings: '{"journal.groupingWindowMinutes":60.0}'),
      );
      final journal = (result as ImportRead).journal;
      expect(journal.exportedAt!.millisecondsSinceEpoch, 1765000000000);
      expect(journal.substanceColors.single.colorArgb, 0xff0000ff);
      // 60 == 60.0 in Dart, and the settings drop a double.
      expect(journal.settings!.values.single, allOf(isA<int>(), 60));
    });

    test('in an encrypted file', () async {
      final sealed = await ZadryaContainer(run: inline).seal(document(), 'pw');
      final file = (await open(sealed) as ImportNeedsPassword).file;
      expect(await file.tryPassword('pw'), isA<ImportRead>());
    });
  });

  test('an unexpected error after the right password is final', () async {
    // A schema that accepts anything lets a wrong type reach the casts.
    final lax = JsonSchema.fromJson({
      r'$schema': 'https://json-schema.org/draft/2020-12/schema',
    });
    final container = ZadryaContainer(run: inline);
    final reader = ImportReader(schema: lax, container: container, run: inline);
    final sealed = await container.seal(
      utf8.encode('{"formatVersion": 1, "experiences": "my private words"}'),
      'pw',
    );
    final opening = await reader.open(fileOf(sealed), pwj: context());
    final file = (opening as ImportNeedsPassword).file;
    final refusal = (await file.tryPassword('pw') as ImportRefused).refusal;
    expect(refusal.kind, ImportRefusalKind.damaged);
    expect(refusal.reason, startsWith('unexpected '));
    expect('$refusal', isNot(contains('private')));
    expect(file.attemptsLeft, 3);
    await expectLater(file.tryPassword('pw'), throwsStateError);
  });

  group('private text', () {
    const secret = 'my private words';

    test('a refusal never quotes the file', () async {
      for (final text in [
        '{"$secret": 1, "$secret": 2}',
        '{"formatVersion": 1, "$secret": "$secret"}',
        '{"experiences": [{"title": "$secret", "text": 5}]}',
        '{"$secret": []}',
      ]) {
        final result = await open(utf8.encode(text)) as ImportRefused;
        expect('${result.refusal}', isNot(contains(secret)));
      }
    });

    test('an error nobody foresaw is a damaged file, by type only', () async {
      final result = await inlineReader().open(
        fileOf(pwjFile('concert-night.json')),
        pwj: context(const _Catalog(canonical: ' ')),
      );
      expect(
        (result as ImportRefused).refusal,
        const ImportRefusal(
          ImportRefusalKind.damaged,
          reason: 'unexpected ArgumentError',
        ),
      );
    });
  });

  test('a wrong context is a mistake of the app, not of the file', () {
    PwjImportContext make(String zone, DateTime at) => PwjImportContext(
      zoneId: zone,
      importedAt: at,
      catalog: const _Catalog(),
    );
    expect(() => make('', DateTime.utc(2026)), throwsArgumentError);
    expect(() => make('Europe/Madrid', DateTime(2026)), throwsArgumentError);
  });

  group('in another isolate, the default', () {
    test('reads the three formats', () async {
      final reader = ImportReader(schema: schema);
      final files = {
        ImportFormat.pwjJson: pwjFile('concert-night.json'),
        ImportFormat.zadryaJson: File(
          'test/fixtures/backup/samples/valid/every-table.json',
        ).readAsBytesSync(),
      };
      for (final MapEntry(key: format, value: bytes) in files.entries) {
        final opening = await reader.open(fileOf(bytes), pwj: context());
        expect((opening as ImportRead).journal.format, format);
      }

      final opening = await reader.open(
        fileOf(containerNamed('the export parameters, an ASCII password')),
        pwj: context(),
      );
      final file = (opening as ImportNeedsPassword).file;
      expect(await file.tryPassword('wrong'), isA<ImportWrongPassword>());
      expect(
        await file.tryPassword('correct horse battery'),
        isA<ImportRead>(),
      );
    });
  });
}

final class _Catalog implements PwjCatalog {
  const new({this.canonical});

  /// The answer for every name; none when null.
  final String? canonical;

  @override
  String? canonicalName(String name) => canonical;

  @override
  Iterable<String> doseUnits(String canonicalName) => const ['mg'];
}

/// A catalog whose lookup finds the memory exhausted.
final class _OutOfMemoryCatalog implements PwjCatalog {
  const new();

  @override
  String? canonicalName(String name) => throw const OutOfMemoryError();

  @override
  Iterable<String> doseUnits(String canonicalName) => const [];
}
