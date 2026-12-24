// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/features/backup/application/import_flow.dart';
import 'package:zadrya/features/onboarding/application/launch_controller.dart';
import 'package:zadrya/features/onboarding/presentation/onboarding_layout.dart';
import 'package:zadrya/features/onboarding/presentation/wipe_outcome.dart';
import 'package:zadrya/features/onboarding/presentation/wipe_screen.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

/// Shown while the start-up check or the initialization runs, and when it
/// fails: a clear message for each failure, with "Try again" when a retry can
/// help (docs/SPEC.md, UC-01; ADR 0013). It is also what a wipe of all data
/// shows while it runs and when it fails, and it offers the wipe, after the
/// retry, when the journal cannot be read (ADR 0043, ADR 0061). When the
/// storage fails, what else can be done comes after the retry too, and giving
/// the journal up comes last, only where there may be one. After an import
/// that was written it says so, since the user may fear for it, or for a second
/// one (ADR 0051).
class SetupScreen extends ConsumerWidget {
  /// Creates the screen.
  const new({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(launchControllerProvider);
    return switch (state) {
      LaunchFailed(
        :final step,
        :final failure,
        :final wipePending,
        :final noJournal,
      ) =>
        _Failure(
          step: step,
          failure: failure,
          wipePending: wipePending,
          noJournal: noJournal,
        ),
      LaunchInitializing(step: InitializationStep.wipe) => const PopScope(
        // No way out half way: Back would leave the app.
        canPop: false,
        child: _Progress(isWipe: true),
      ),
      _ => const _Progress(),
    };
  }
}

class _Progress extends StatelessWidget {
  const new({this.isWipe = false});

  final bool isWipe;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final text = isWipe ? l10n.wipeInProgress : l10n.setupInProgress;
    return OnboardingLayout(
      children: [
        const SizedBox(height: 48),
        Semantics(
          liveRegion: true,
          label: text,
          child: const ExcludeSemantics(
            child: Center(child: CircularProgressIndicator()),
          ),
        ),
        const SizedBox(height: 24),
        ExcludeSemantics(
          child: Text(
            text,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyLarge,
          ),
        ),
      ],
    );
  }
}

class _Failure extends ConsumerWidget {
  const new({
    required this.step,
    required this.failure,
    required this.wipePending,
    required this.noJournal,
  });

  final InitializationStep step;
  final InitializationFailure failure;
  final bool wipePending;
  final bool noJournal;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    // Never for a start that could not read whether a wipe was pending: the
    // journal may be intact, and nobody may have asked for a wipe.
    final wipeUnfinished =
        step == InitializationStep.wipe &&
        (wipePending || ref.watch(lastWipeProvider) is WipeUnfinished);
    // Not when the journal cannot be read: the retry reads it again then, and
    // whether the import is safe is not known.
    final importSaved =
        failure.canRetry &&
        !failure.offersWipe &&
        ref.watch(lastOnboardingImportProvider) != null;
    return OnboardingLayout(
      children: [
        if (!wipeUnfinished)
          WipeOutcomeCard(onStorageFailure: failure is StorageFailed),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: Icon(
            Icons.error_outline,
            size: 48,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 16),
        OnboardingHeading(
          wipeUnfinished ? l10n.wipeUnfinishedTitle : l10n.setupFailedTitle,
        ),
        const SizedBox(height: 16),
        if (wipeUnfinished) ...[
          Text(l10n.wipeUnfinishedBody, style: theme.textTheme.bodyLarge),
          const SizedBox(height: 16),
        ],
        Semantics(
          container: true,
          liveRegion: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (importSaved) ...[
                Text(
                  l10n.onboardingImportSaved,
                  style: theme.textTheme.bodyLarge,
                ),
                const SizedBox(height: 16),
              ],
              Text(
                failureMessage(l10n, failure),
                style: theme.textTheme.bodyLarge,
              ),
            ],
          ),
        ),
        if (failure.canRetry) ...[
          const SizedBox(height: 32),
          FilledButton(
            style: onboardingButtonStyle,
            onPressed: () =>
                ref.read(launchControllerProvider.notifier).retry(),
            child: Text(l10n.setupRetry),
          ),
        ],
        if (failure is StorageFailed) ...[
          const SizedBox(height: 32),
          Text(l10n.setupStorageUpdate, style: theme.textTheme.bodyLarge),
          if (wipeUnfinished || !noJournal) ...[
            const SizedBox(height: 16),
            Text(
              wipeUnfinished
                  ? l10n.setupStorageWipeLeft
                  : l10n.setupStorageGiveUp,
              style: theme.textTheme.bodyLarge,
            ),
          ],
        ],
        if (failure.offersWipe) ...[
          const SizedBox(height: 32),
          Semantics(
            header: true,
            child: Text(
              l10n.unreadableOfferTitle,
              style: theme.textTheme.titleLarge,
            ),
          ),
          for (final text in [
            l10n.unreadableOfferBody,
            l10n.unreadableNoRecovery,
            l10n.unreadableNoUndo,
            l10n.unreadableImportLater,
          ]) ...[
            const SizedBox(height: 12),
            Text(text, style: theme.textTheme.bodyLarge),
          ],
          const SizedBox(height: 16),
          OutlinedButton(
            style: onboardingButtonStyle,
            onPressed: () => unawaited(openWipeScreen(context)),
            child: Text(l10n.settingsWipe),
          ),
        ],
      ],
    );
  }
}

/// The message shown for [failure].
String failureMessage(AppLocalizations l10n, InitializationFailure failure) =>
    switch (failure) {
      KeyStoreUnavailable() => l10n.setupFailureKeyStore,
      KeyMissingForExistingDatabase() => l10n.setupFailureKeyMissing,
      StoredKeyMalformed() => l10n.setupFailureKeyMalformed,
      BackupExclusionFailed() => l10n.setupFailureBackup,
      DatabaseUnreadable() => l10n.setupFailureDatabaseUnreadable,
      DatabaseFromNewerApp() => l10n.setupFailureDatabaseNewer,
      BundledDatasetInvalid() => l10n.setupFailureDataset,
      StorageFailed() => l10n.setupFailureStorage,
      WorkStillRunning() => l10n.setupFailureWorkRunning,
    };
