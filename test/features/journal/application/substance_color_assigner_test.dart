// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/core/domain/substance_colors.dart';
import 'package:zadrya/features/dataset/application/active_dataset.dart';
import 'package:zadrya/features/dataset/domain/models/substance_dataset.dart';
import 'package:zadrya/features/journal/application/journal_providers.dart';
import 'package:zadrya/features/journal/application/substance_color_assigner.dart';
import 'package:zadrya/features/onboarding/application/app_database_provider.dart';
import 'package:zadrya/features/onboarding/application/launch_controller.dart';

import '../../onboarding/fake_initialization_ports.dart';
import '../../substances/presentation/screen_dataset.dart';
import '../data/journal_test_support.dart';

const _experience = '019ad2a0-0000-7000-8000-0000000000e1';
const _custom = '019ad2a0-0000-7000-8000-0000000000c5';

void main() {
  late AppDatabase db;
  late ProviderContainer container;
  late bool hasDataset;

  /// The dataset while it loads.
  Completer<SubstanceDataset>? dataset;
  var ids = 0;

  setUp(() async {
    db = openTestDatabase();
    hasDataset = true;
    dataset = null;
    await insertRawExperience(db, _experience);
    container = ProviderContainer(
      retry: (_, _) => null,
      overrides: [
        initializationPortsProvider.overrideWithValue(
          FakeInitializationPorts(FakeDevice.onboarded()),
        ),
        appDatabaseProvider.overrideWithValue(db),
        activeDatasetProvider.overrideWith(
          (ref) async => !hasDataset
              ? throw StateError('no dataset')
              : await dataset?.future ?? screenDataset,
        ),
      ],
    );
  });
  tearDown(() async {
    container.dispose();
    await db.close();
  });

  Future<void> take(String substance, {int at = 0}) => insertRawIngestion(
    db,
    id: '019ad2a0-0000-7000-8000-${(++ids).toString().padLeft(12, '0')}',
    experienceId: _experience,
    substanceRef: substance,
    startAt: at,
  );

  Future<void> settle() =>
      Future<void>.delayed(const Duration(milliseconds: 150));

  Future<Map<String, int>> colors() async => {
    for (final row in await db.select(db.substanceColors).get())
      row.substanceRef: row.colorArgb,
  };

  test(
    'colors the journal of an earlier version, in the order taken',
    () async {
      await take('Caffeine', at: 2);
      await take('MDMA', at: 3);
      await take('Unknown', at: 1);
      container.read(substanceColorAssignerProvider);
      await settle();
      expect(await colors(), {
        'Unknown': SubstanceColor.grey.assignedArgb,
        'Caffeine': SubstanceColor.gold.assignedArgb,
        'MDMA': SubstanceColor.pink.assignedArgb,
      });
    },
  );

  test('colors what is logged later, and leaves every stored color', () async {
    container.read(substanceColorAssignerProvider);
    await settle();
    final repository = container.read(ingestionRepositoryProvider);
    await repository.setSubstanceColor('MDMA', 0xFF123456);
    await take('MDMA');
    await take('Caffeine');
    await settle();
    expect(await colors(), {
      'MDMA': 0xFF123456,
      'Caffeine': SubstanceColor.gold.assignedArgb,
    });
    // The very same color, now the user's.
    await repository.setSubstanceColor('Caffeine', SubstanceColor.gold.argb);
    await take('Caffeine');
    await settle();
    expect((await colors())['Caffeine'], SubstanceColor.gold.argb);
  });

  test(
    'a custom substance gets one, one that is not stored does not',
    () async {
      await take(_custom);
      container.read(substanceColorAssignerProvider);
      await settle();
      expect(await colors(), isEmpty);
      await db
          .into(db.customSubstances)
          .insert(
            CustomSubstancesCompanion.insert(
              id: _custom,
              name: 'Tea',
              units: 'g',
              description: const Value(''),
            ),
          );
      await take('MDMA');
      await settle();
      expect(await colors(), {
        _custom: SubstanceColor.grey.assignedArgb,
        'MDMA': SubstanceColor.pink.assignedArgb,
      });
    },
  );

  test('without the dataset it writes nothing until it is there', () async {
    // Grey for good would be wrong once the dataset is there again.
    hasDataset = false;
    await take('MDMA');
    container.read(substanceColorAssignerProvider);
    await settle();
    expect(await colors(), isEmpty);
    hasDataset = true;
    container.invalidate(activeDatasetProvider);
    await settle();
    expect(await colors(), {'MDMA': SubstanceColor.pink.assignedArgb});
  });

  test('a wipe that starts while the dataset loads ends it', () async {
    final loading = dataset = Completer<SubstanceDataset>();
    await take('MDMA');
    container.read(substanceColorAssignerProvider);
    await settle();
    final wiped = container
        .read(launchControllerProvider.notifier)
        .wipeAllData();
    expect(container.read(launchControllerProvider), isNot(isA<LaunchReady>()));
    loading.complete(screenDataset);
    await settle();
    expect(await colors(), isEmpty);
    await wiped;
  });
}
