// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/features/onboarding/application/launch_controller.dart';
import 'package:zadrya/features/onboarding/presentation/onboarding_layout.dart';
import 'package:zadrya/features/onboarding/presentation/wipe_outcome.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

/// The first screen of UC-01: what Zadrya is, the harm reduction notice (not
/// medical advice) and the age confirmation. "Continue" is enabled only once
/// the user confirms they are 18 or older.
class WelcomeScreen extends ConsumerStatefulWidget {
  /// Creates the screen.
  const new({super.key});

  @override
  ConsumerState<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends ConsumerState<WelcomeScreen> {
  bool _adult = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return OnboardingLayout(
      children: [
        // After a wipe, the user is told that it finished.
        const WipeOutcomeCard(),
        OnboardingHeading(l10n.welcomeTitle),
        const SizedBox(height: 16),
        Text(l10n.welcomeIntro, style: theme.textTheme.bodyLarge),
        const SizedBox(height: 24),
        Card(
          margin: EdgeInsets.zero,
          color: colors.surfaceContainer,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.health_and_safety_outlined,
                  color: colors.onSurfaceVariant,
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Semantics(
                        header: true,
                        child: Text(
                          l10n.harmReductionNoticeTitle,
                          style: theme.textTheme.titleMedium,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        l10n.harmReductionNoticeBody,
                        style: theme.textTheme.bodyMedium,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 24),
        CheckboxListTile(
          value: _adult,
          onChanged: (value) => setState(() => _adult = value ?? false),
          controlAffinity: ListTileControlAffinity.leading,
          contentPadding: EdgeInsets.zero,
          title: Text(l10n.ageConfirmation),
          subtitle: Text(l10n.ageRequirement),
        ),
        const SizedBox(height: 24),
        FilledButton(
          style: onboardingButtonStyle,
          onPressed: _adult
              ? () =>
                    ref.read(launchControllerProvider.notifier).confirmWelcome()
              : null,
          child: Text(l10n.welcomeContinue),
        ),
      ],
    );
  }
}
