// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/features/onboarding/application/launch_controller.dart';
import 'package:zadrya/features/onboarding/presentation/onboarding_layout.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

/// Shown while the start-up check or the initialization runs, and when it
/// fails: a clear message for each failure, with "Try again" when a retry
/// can help (docs/SPEC.md, UC-01; ADR 0013).
class SetupScreen extends ConsumerWidget {
  /// Creates the screen.
  const new({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(launchControllerProvider);
    return switch (state) {
      LaunchFailed(:final failure) => _Failure(failure: failure),
      _ => const _Progress(),
    };
  }
}

class _Progress extends StatelessWidget {
  const new();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return OnboardingLayout(
      children: [
        const SizedBox(height: 48),
        Semantics(
          liveRegion: true,
          label: l10n.setupInProgress,
          child: const ExcludeSemantics(
            child: Center(child: CircularProgressIndicator()),
          ),
        ),
        const SizedBox(height: 24),
        ExcludeSemantics(
          child: Text(
            l10n.setupInProgress,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyLarge,
          ),
        ),
      ],
    );
  }
}

class _Failure extends ConsumerWidget {
  const new({required this.failure});

  final InitializationFailure failure;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return OnboardingLayout(
      children: [
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: Icon(
            Icons.error_outline,
            size: 48,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 16),
        OnboardingHeading(l10n.setupFailedTitle),
        const SizedBox(height: 16),
        Semantics(
          liveRegion: true,
          child: Text(
            failureMessage(l10n, failure),
            style: theme.textTheme.bodyLarge,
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
