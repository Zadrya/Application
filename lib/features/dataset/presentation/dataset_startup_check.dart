// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/features/dataset/application/dataset_update.dart';
import 'package:zadrya/features/dataset/presentation/dataset_update_prompt.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

/// Runs the start-up dataset check once the tabs are on screen, without
/// delaying them, and never in the background
/// (docs/adr/0046-dataset-update-flow.md). The check itself decides whether
/// it may run: only with the switch stored on and a check due.
///
/// Its outcome is quiet: only a new dataset is told, in a snack bar that
/// blocks nothing. Every failure stays silent (Settings shows the last
/// check).
class DatasetStartupCheck extends ConsumerStatefulWidget {
  /// Creates the widget around [child].
  const new({required this.child, super.key});

  /// What it wraps: the tabs.
  final Widget child;

  @override
  ConsumerState<DatasetStartupCheck> createState() =>
      _DatasetStartupCheckState();
}

class _DatasetStartupCheckState extends ConsumerState<DatasetStartupCheck> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_check()));
  }

  Future<void> _check() async {
    if (!mounted) return;
    final result = await ref
        .read(datasetUpdateProvider.notifier)
        .startupCheck();
    if (!mounted || result == null || !result.outcome.isNewDataset) return;
    // Already in use, or replaced by a restore.
    if (ref.read(datasetUpdateProvider).ready != result.version) return;
    showNewDatasetReady(
      ProviderScope.containerOf(context, listen: false),
      AppLocalizations.of(context),
      ScaffoldMessenger.of(context),
    );
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
