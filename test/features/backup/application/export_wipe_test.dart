// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/core/platform/backup_exclusion.dart';
import 'package:zadrya/core/security/database_key_manager.dart';
import 'package:zadrya/core/time/clock.dart';
import 'package:zadrya/core/time/time_providers.dart';
import 'package:zadrya/core/work/work_in_flight.dart';
import 'package:zadrya/features/backup/application/export_service.dart';
import 'package:zadrya/features/backup/data/export_staging.dart';
import 'package:zadrya/features/backup/data/share_sheet.dart';
import 'package:zadrya/features/dataset/data/dataset_file_store.dart';
import 'package:zadrya/features/dataset/data/dataset_repository.dart';
import 'package:zadrya/features/dataset/domain/semantic_version.dart';
import 'package:zadrya/features/onboarding/application/app_database_provider.dart';
import 'package:zadrya/features/onboarding/application/launch_controller.dart';
import 'package:zadrya/features/onboarding/data/platform_initialization_ports.dart';
import 'package:zadrya/features/surfaces/data/live_display_port.dart';

import '../../../core/platform/fake_app_icon_switcher.dart';
import '../../../core/platform/fake_local_notifications.dart';
import '../../../core/platform/fake_lost_pick_data.dart';
import '../../../core/security/fake_key_store.dart';
import '../../dataset/domain/release_builder.dart';
import '../../journal/data/journal_test_support.dart';
import '../../surfaces/data/fake_surface_store.dart';
import '../fake_share_sheet.dart';

/// A [FakeBackupExclusion] that also creates the directory, as both real
/// implementations do (ADR 0012).
final class _CreatingBackupExclusion extends FakeBackupExclusion {
  @override
  Future<void> ensureExcluded(Directory directory) async {
    await super.ensureExcluded(directory);
    directory.createSync(recursive: true);
  }
}

/// A staging file that is written for real, and whose write then ends only
/// when the test says.
final class _HeldFile implements File {
  new(this._file, this._written, this._hold);

  final File _file;
  final Completer<void> _written;
  final Future<void> _hold;

  @override
  Directory get parent => _file.parent;

  @override
  Future<File> writeAsBytes(
    List<int> bytes, {
    FileMode mode = FileMode.write,
    bool flush = false,
  }) async {
    await _file.writeAsBytes(bytes, mode: mode, flush: flush);
    _written.complete();
    await _hold;
    return this;
  }

  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The wipe of UC-14 while an export runs, over the real ports, database,
/// key derivation and files; only the share sheet is replaced
/// (docs/adr/0043-wiping-all-data.md, "Work in flight ends before step 1";
/// docs/adr/0045-export-flow-and-plain-json-warning.md).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const password = 'correct horse battery';
  final requests = <String, ExportRequest>{
    'a sealed': const EncryptedExport(password),
    'a plain': const PlainExport(),
  };
  final schemas = vendoredSchemas();
  final bundledBytes = File('assets/dataset/substances.json').readAsBytesSync();
  final clock = FixedClock(DateTime.utc(2026, 12, 22, 9));
  late Directory temp;
  late Directory scratch;
  late AppDirectories dirs;
  late FakeKeyStore keys;
  late PlatformInitializationPorts ports;
  late FakeShareSheet sheet;
  late WorkInFlight work;
  late ProviderContainer container;

  LaunchState launch() => container.read(launchControllerProvider);
  LaunchController controller() =>
      container.read(launchControllerProvider.notifier);

  Future<void> until(bool Function() done) async {
    for (var tries = 0; tries < 10000; tries++) {
      if (done()) return;
      await Future<void>.delayed(const Duration(milliseconds: 1));
    }
    fail('the expected step never came');
  }

  /// Every file in every directory of the app.
  List<String> files() => [
    for (final entity in temp.listSync(recursive: true))
      if (entity is File) entity.path.substring(temp.path.length + 1),
  ];

  List<String> exportFiles() => [
    for (final file in files())
      if (file.startsWith('cache/')) file,
  ];

  setUp(() async {
    temp = Directory.systemTemp.createTempSync('zadrya_export_wipe_');
    scratch = Directory('${temp.path}/cache')..createSync();
    dirs = AppDirectories(
      database: Directory('${temp.path}/support/database'),
      dataset: Directory('${temp.path}/support/dataset'),
    );
    keys = FakeKeyStore();
    sheet = FakeShareSheet();
    work = WorkInFlight(timeout: const Duration(minutes: 1));
    ports = PlatformInitializationPorts(
      keys: DatabaseKeyManager(keys),
      backup: _CreatingBackupExclusion(),
      lostPick: FakeLostPickData(),
      notifications: FakeLocalNotifications(),
      surfaces: FakeSurfaceStore(),
      appIcon: FakeAppIconSwitcher(),
      liveDisplay: const NoLiveDisplay(),
      directories: () async => dirs,
      scratchDirectories: () async => [scratch],
      datasetRepository: (db, directory) async => DatasetRepository(
        database: db,
        store: DatasetFileStore(directory),
        bundledBytes: () async => bundledBytes,
        schemas: schemas,
        pinnedKeys: const [],
        appVersion: const SemanticVersion(0, 1, 0),
        clock: clock.now,
      ),
      inBackground: false,
    );
  });

  tearDown(() async {
    container.dispose();
    await ports.close();
    temp.deleteSync(recursive: true);
  });

  /// Goes through the onboarding to the tabs, with one experience stored.
  Future<ExportService> openTabs() async {
    container = ProviderContainer(
      overrides: [
        initializationPortsProvider.overrideWithValue(ports),
        workInFlightProvider.overrideWithValue(work),
        clockProvider.overrideWithValue(clock),
        shareSheetProvider.overrideWithValue(sheet),
        exportStagingProvider.overrideWithValue(
          ExportStaging(roots: () async => [scratch]),
        ),
      ],
    )..listen(launchControllerProvider, (_, _) {});
    await until(() => launch() is LaunchWelcome);
    await controller().confirmWelcome();
    await controller().startFresh();
    expect(launch(), isA<LaunchReady>());
    await insertRawExperience(
      container.read(appDatabaseProvider),
      '019b0000-0000-7000-8000-000000000001',
    );
    final exports = container.read(exportServiceProvider);
    return exports;
  }

  /// Nothing of step 1 or later has happened.
  void expectWipeWaits() {
    expect(ports.database, isNotNull, reason: 'the database is still open');
    expect(dirs.wipeMarker.existsSync(), isFalse);
    expect(keys.storedKey, isNotNull);
  }

  /// Checks at every turn of the event loop that the wipe deletes nothing
  /// before [export] ends, and returns how it ended.
  Future<ExportResult> expectEndsFirst(Future<ExportResult> export) async {
    ExportResult? ended;
    unawaited(export.then((result) => ended = result));
    await until(() {
      if (ended == null) expectWipeWaits();
      return ended != null;
    });
    return ended!;
  }

  /// The wipe is complete, and no file follows it.
  Future<void> expectNothingLeft() async {
    expect(launch(), isA<LaunchWelcome>());
    expect(files(), isEmpty);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(files(), isEmpty);
  }

  for (final MapEntry(key: name, value: request) in requests.entries) {
    test('$name export that reads the journal ends first', () async {
      final exports = await openTabs();
      // An open transaction keeps the read of the export waiting.
      final hold = Completer<void>();
      final other = container
          .read(appDatabaseProvider)
          .transaction(() => hold.future);
      final export = exports.export(
        request,
        cancellation: ExportCancellation(),
      );
      final wipe = controller().wipeAllData();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expectWipeWaits();

      hold.complete();
      await other;
      expect(await expectEndsFirst(export), isA<ExportCancelled>());
      expect(await wipe, const WipeCompleted());
      expect(sheet.shared, isEmpty);
      await expectNothingLeft();
    });

    test('$name export that wrote its file ends first, and the file goes, '
        'and none may start until the wipe is over', () async {
      final exports = await openTabs();
      final written = Completer<void>();
      final hold = Completer<void>();
      final export = IOOverrides.runZoned(
        () => exports.export(request, cancellation: ExportCancellation()),
        createFile: (path) {
          final file = Zone.root.run(() => File(path));
          return path.contains('/export-staging/')
              ? _HeldFile(file, written, hold.future)
              : file;
        },
      );
      await written.future;
      expect(exportFiles(), hasLength(1));

      final wipe = controller().wipeAllData();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expectWipeWaits();
      expect(
        await exports.export(request, cancellation: ExportCancellation()),
        isA<ExportCancelled>(),
      );

      hold.complete();
      expect(await expectEndsFirst(export), isA<ExportCancelled>());
      expect(await wipe, const WipeCompleted());
      expect(sheet.shared, isEmpty);
      await expectNothingLeft();
    });

    test('$name export whose share sheet is open loses its files, and the '
        'wipe does not wait for the sheet', () async {
      final exports = await openTabs();
      final open = Completer<void>();
      final reached = Completer<void>();
      final copy = File('${scratch.path}/share_plus/zadrya');
      sheet.whileOpen = () async {
        await copy.create(recursive: true);
        await copy.writeAsBytes(sheet.shared.single.bytes);
        reached.complete();
        await open.future;
      };
      final export = exports.export(
        request,
        cancellation: ExportCancellation(),
      );
      await reached.future;
      expect(exportFiles(), hasLength(2));

      expect(await controller().wipeAllData(), const WipeCompleted());
      await expectNothingLeft();

      open.complete();
      await export;
      await expectNothingLeft();
    });
  }

  test('a key derivation ends first, and its file is never written', () async {
    final exports = await openTabs();
    final deriving = Completer<void>();
    final export = exports.export(
      const EncryptedExport(password),
      cancellation: ExportCancellation(),
      onStage: (stage) {
        if (stage == ExportStage.encrypting) deriving.complete();
      },
    );
    await deriving.future;
    final wipe = controller().wipeAllData();

    expect(await expectEndsFirst(export), isA<ExportCancelled>());
    expect(await wipe, const WipeCompleted());
    expect(sheet.shared, isEmpty);
    await expectNothingLeft();
  });

  test('a derivation longer than the limit does not keep the data, and the '
      'wipe ends with the retry', () async {
    work = WorkInFlight(timeout: const Duration(milliseconds: 50));
    final exports = await openTabs();
    final deriving = Completer<void>();
    final export = exports.export(
      const EncryptedExport(password),
      cancellation: ExportCancellation(),
      onStage: (stage) {
        if (stage == ExportStage.encrypting) deriving.complete();
      },
    );
    await deriving.future;

    expect(await controller().wipeAllData(), isA<WipeUnfinished>());
    expect(launch(), isA<LaunchFailed>());
    expect(keys.storedKey, isNull);
    expect(files(), ['support/database/${AppDirectories.wipeMarkerName}']);

    expect(await export, isA<ExportCancelled>());
    // A slow machine may need more than the short limit here too.
    for (var tries = 0; tries < 50 && launch() is LaunchFailed; tries++) {
      await controller().retry();
    }
    await expectNothingLeft();
  });

  test('a copy the share plugin starts late finds nothing to copy', () async {
    final exports = await openTabs();
    final open = Completer<void>();
    final reached = Completer<void>();
    sheet.whileOpen = () async {
      reached.complete();
      await open.future;
      // As share_plus does on its own thread: the directory, then the copy.
      Directory('${scratch.path}/share_plus').createSync();
      try {
        sheet.shared.single.file.copySync('${scratch.path}/share_plus/zadrya');
      } on FileSystemException {
        throw const ShareSheetException();
      }
    };
    final export = exports.export(
      const PlainExport(),
      cancellation: ExportCancellation(),
    );
    await reached.future;
    expect(await controller().wipeAllData(), const WipeCompleted());

    open.complete();
    expect(await export, isA<ExportFailed>());
    await expectNothingLeft();
  });

  test('a staging file that cannot be deleted while the sheet is open keeps '
      'the wipe unfinished until it can', () async {
    final exports = await openTabs();
    final open = Completer<void>();
    final reached = Completer<void>();
    sheet.whileOpen = () {
      reached.complete();
      return open.future;
    };
    final export = exports.export(
      const PlainExport(),
      cancellation: ExportCancellation(),
    );
    await reached.future;
    final locked = sheet.shared.single.file.parent.path;
    await Process.run('chmod', ['500', locked]);

    expect(await controller().wipeAllData(), isA<WipeUnfinished>());
    expect(keys.storedKey, isNull);
    expect(launch(), isA<LaunchFailed>());

    await Process.run('chmod', ['700', locked]);
    await controller().retry();
    await expectNothingLeft();
    open.complete();
    await export;
  });

  test('a wipe that is cancelled lets an export start again', () async {
    final exports = await openTabs();
    keys.fault = FakeKeyStoreFault.failDelete;
    expect(await controller().wipeAllData(), isA<WipeCancelled>());
    expect(launch(), isA<LaunchReady>());
    expect(
      await exports.export(
        const PlainExport(),
        cancellation: ExportCancellation(),
      ),
      isA<ExportShared>(),
    );
  });
}
