// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/features/onboarding/application/launch_controller.dart';
import 'package:zadrya/features/onboarding/presentation/onboarding_layout.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

/// The last screen of UC-01: import from PsychonautWiki Journal or start
/// fresh.
///
/// Import comes with UC-12 in a later phase, so its button is shown disabled
/// with a note saying so; the note is read together with the button
/// (ADR 0013).
class ChoiceScreen extends ConsumerWidget {
  /// Creates the screen.
  const new({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final secondary = theme.textTheme.bodyMedium!.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return OnboardingLayout(
      children: [
        OnboardingHeading(l10n.choiceTitle),
        const SizedBox(height: 32),
        MergeSemantics(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FilledButton.icon(
                style: onboardingButtonStyle,
                onPressed: () =>
                    ref.read(launchControllerProvider.notifier).startFresh(),
                icon: const Icon(Icons.edit_note),
                label: Text(l10n.startFresh),
              ),
              const SizedBox(height: 8),
              Text(l10n.startFreshDescription, style: secondary),
            ],
          ),
        ),
        const SizedBox(height: 32),
        MergeSemantics(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              OutlinedButton.icon(
                style: onboardingButtonStyle,
                onPressed: null,
                icon: const Icon(Icons.file_download_outlined),
                label: Text(l10n.importFromJournal),
              ),
              const SizedBox(height: 8),
              Text(l10n.importAvailableLater, style: secondary),
            ],
          ),
        ),
      ],
    );
  }
}
