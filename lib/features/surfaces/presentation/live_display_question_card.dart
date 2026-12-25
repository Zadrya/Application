// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/features/settings/application/settings_providers.dart';
import 'package:zadrya/features/surfaces/application/live_display_controller.dart';
import 'package:zadrya/features/surfaces/application/live_display_question.dart';
import 'package:zadrya/features/surfaces/application/name_visibility_provider.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

/// Asks once whether to show the live display with substance names, without
/// them, or not at all (docs/adr/0062-live-display.md, "The answer").
///
/// A card and not a dialog: it covers nothing, not even the undo of the dose
/// just logged, and it can be left without an answer, which shows nothing.
/// The answers look the same, so none is suggested. It is empty when there is
/// nothing to ask.
class LiveDisplayQuestionCard extends ConsumerStatefulWidget {
  /// Creates the card.
  const new({super.key});

  @override
  ConsumerState<LiveDisplayQuestionCard> createState() =>
      _LiveDisplayQuestionCardState();
}

class _LiveDisplayQuestionCardState
    extends ConsumerState<LiveDisplayQuestionCard> {
  bool _isSaving = false;

  @override
  Widget build(BuildContext context) {
    if (!ref.watch(liveDisplayQuestionDueProvider)) {
      return const SizedBox.shrink();
    }
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final text = theme.textTheme.bodyMedium!.copyWith(color: scheme.onSurface);
    // Names that Settings hides are never shown by an answer here.
    final canName = ref.watch(substanceNamesVisibleProvider);
    Widget answer(String label, {required bool isWanted, bool hide = false}) =>
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: OutlinedButton(
            onPressed: _isSaving
                ? null
                : () => _answer(isWanted: isWanted, hideNames: hide),
            child: Text(label, textAlign: TextAlign.center),
          ),
        );
    return Card(
      margin: const EdgeInsets.only(top: 8),
      color: scheme.surfaceContainerHigh,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(
                l10n.liveDisplayQuestionTitle,
                style: theme.textTheme.titleMedium!.copyWith(
                  color: scheme.onSurface,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(l10n.liveDisplayQuestionBody, style: text),
            const SizedBox(height: 8),
            Text(
              canName
                  ? l10n.liveDisplayQuestionNames
                  : l10n.liveDisplayQuestionNamesHidden,
              style: text,
            ),
            if (canName)
              answer(l10n.liveDisplayAnswerWithNames, isWanted: true),
            answer(
              l10n.liveDisplayAnswerWithoutNames,
              isWanted: true,
              hide: true,
            ),
            answer(l10n.liveDisplayAnswerNo, isWanted: false),
          ],
        ),
      ),
    );
  }

  Future<void> _answer({
    required bool isWanted,
    required bool hideNames,
  }) async {
    // Two taps can come before the buttons are drawn as disabled: the first
    // answer counts.
    if (_isSaving) return;
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context);
    setState(() => _isSaving = true);
    if (isWanted) {
      // Not awaited: the system may ask the user first. The card is gone then,
      // and nothing else would say why nothing is shown.
      unawaited(
        ref
            .read(liveDisplayControllerProvider.notifier)
            .isNextYesForbidden()
            .then((isForbidden) {
              if (!isForbidden || !messenger.mounted) return;
              messenger.showSnackBar(
                SnackBar(
                  content: Text(l10n.liveDisplayAnswerNotAllowed),
                  duration: const Duration(seconds: 10),
                ),
              );
            }),
      );
    }
    try {
      await ref
          .read(settingsRepositoryProvider)
          .writeLiveDisplayAnswer(isWanted: isWanted, hideNames: hideNames);
    } on Object {
      messenger.showSnackBar(SnackBar(content: Text(l10n.settingsSaveFailed)));
      // Only now: a stored answer is not given twice.
      if (mounted) setState(() => _isSaving = false);
    }
  }
}
