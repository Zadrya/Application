// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:zadrya/features/journal/application/journal_providers.dart';
import 'package:zadrya/features/onboarding/application/launch_controller.dart';
import 'package:zadrya/features/substances/application/substance_catalog.dart';

part 'substance_color_assigner.g.dart';

/// Gives a color to every substance of the journal that has none, however it
/// came in: logged now or before there were colors, edited, or imported
/// (docs/adr/0066-substance-colors.md). `ZadryaApp` keeps it for the whole run.
///
/// Nothing waits for it, and no failure reaches the screen: a substance
/// without a color is drawn as an empty ring. It tries again at the next change
/// of the journal, when the dataset can be read again, or at the next start.
@Riverpod(keepAlive: true)
class SubstanceColorAssigner extends _$SubstanceColorAssigner {
  StreamSubscription<void>? _missing;
  ProviderSubscription<Object?>? _catalog;
  int _run = 0;

  @override
  void build() {
    // Not `ref.listen`: Riverpod pauses it while nothing listens to this
    // notifier.
    final launch = ref.container.listen(
      launchControllerProvider,
      (_, launch) => _follow(launch),
      fireImmediately: true,
    );
    ref.onDispose(() {
      launch.close();
      _stop();
    });
  }

  void _stop() {
    _run++;
    unawaited(_missing?.cancel());
    _missing = null;
    _catalog?.close();
    _catalog = null;
  }

  void _follow(LaunchState launch) {
    _stop();
    if (launch is! LaunchReady) return;
    final run = _run;
    // The providers over the launch are told of it after this, or before.
    scheduleMicrotask(() {
      if (run != _run) return;
      final IngestionRepository repository;
      try {
        repository = ref.read(ingestionRepositoryProvider);
      } on Object {
        // No database, so no substance.
        return;
      }
      _missing = repository.watchSubstancesWithoutColor().listen((missing) {
        if (missing.isNotEmpty) unawaited(_assign(repository, run));
      }, onError: (Object _) {});
    });
  }

  Future<void> _assign(IngestionRepository repository, int run) async {
    try {
      final catalog = await ref.read(substanceCatalogProvider.future);
      if (run == _run) await repository.assignMissingColors(catalog.familyOf);
    } on Object {
      if (run != _run) return;
      _catalog ??= ref.container.listen<AsyncValue<SubstanceCatalog>>(
        substanceCatalogProvider,
        (_, read) {
          if (read.hasError || !read.hasValue) return;
          unawaited(_assign(repository, run));
        },
      );
    }
  }
}
