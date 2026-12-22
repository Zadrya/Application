// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/features/dataset/application/dataset_settings.dart';
import 'package:zadrya/features/dataset/application/dataset_update.dart';
import 'package:zadrya/features/dataset/domain/semantic_version.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

/// What the user is told about the outcome of [result]
/// (docs/adr/0046-dataset-update-flow.md): plain words, and that nothing
/// changed when a check failed. A new dataset is also told by the prompt.
String updateOutcomeText(AppLocalizations l10n, UpdateCheckResult result) =>
    switch (result.outcome) {
      UpdateCheckOutcome.upToDate => l10n.datasetUpdateUpToDate,
      UpdateCheckOutcome.installed => l10n.datasetUpdateReady(
        '${result.version}',
      ),
      UpdateCheckOutcome.offline => l10n.datasetUpdateOffline,
      UpdateCheckOutcome.notVerified => l10n.datasetUpdateNotVerified,
      UpdateCheckOutcome.incompatible => l10n.datasetUpdateIncompatible,
      UpdateCheckOutcome.tooLarge => l10n.datasetUpdateTooLarge,
      UpdateCheckOutcome.unexpectedResponse => l10n.datasetUpdateUnexpected,
      UpdateCheckOutcome.storageFailed => l10n.datasetUpdateStorageFailed,
      UpdateCheckOutcome.cancelled => l10n.datasetUpdateCancelled,
    };

/// Asks "Use the new substance data now?" for [version]; true for "Use
/// now", false for "Later" or a dismissal.
Future<bool> showUseNewDatasetDialog(
  BuildContext context,
  SemanticVersion version,
) async {
  final l10n = AppLocalizations.of(context);
  final choice = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      scrollable: true,
      title: Semantics(
        header: true,
        child: Text(l10n.datasetUpdateDialogTitle),
      ),
      content: Text(l10n.datasetUpdateDialogBody('$version')),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.datasetUpdateLater),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(l10n.datasetUpdateUseNow),
        ),
      ],
    ),
  );
  return choice ?? false;
}

/// Tells in a snack bar that a new dataset is ready, with a "Use now" action
/// that blocks nothing; it is used at the next start otherwise.
///
/// It takes the [container] because the snack bar can outlive the widget
/// that showed it.
void showNewDatasetReady(
  ProviderContainer container,
  AppLocalizations l10n,
  ScaffoldMessengerState messenger,
) {
  messenger.showSnackBar(
    SnackBar(
      content: Text(l10n.datasetUpdateReadyShort),
      duration: const Duration(seconds: 10),
      persist: false,
      action: SnackBarAction(
        label: l10n.datasetUpdateUseNow,
        onPressed: () => unawaited(useNewDataset(container, l10n, messenger)),
      ),
    ),
  );
}

/// Starts using the installed dataset now, and tells the user how it went
/// in a snack bar of [messenger]. While a check runs it only says to wait:
/// the check may be replacing that very dataset.
Future<void> useNewDataset(
  ProviderContainer container,
  AppLocalizations l10n,
  ScaffoldMessengerState messenger,
) async {
  String message;
  if (container.read(datasetUpdateProvider).isRunning) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(l10n.datasetUpdateUseWait), persist: false),
      );
    return;
  }
  try {
    final inUse = await container
        .read(datasetSettingsProvider.notifier)
        .useInstalled();
    message = inUse ? l10n.datasetUpdateInUse : l10n.datasetUpdateSetAside;
  } on Object {
    message = l10n.datasetUpdateUseFailed;
  }
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message), persist: false));
}
