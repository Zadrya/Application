// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/platform/notification_history.dart';
import 'package:zadrya/features/onboarding/application/launch_controller.dart';
import 'package:zadrya/features/onboarding/domain/data_wipe.dart';
import 'package:zadrya/features/onboarding/presentation/tell_on_tabs.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

/// What the user is told about [outcome] (docs/adr/0043-wiping-all-data.md,
/// "The screen"): never that a wipe finished when it did not, nor that the
/// next start will finish it. With [onStorageFailure], for the screen of a
/// `StorageFailed`, without the advice that screen gives itself after its
/// retry. With [historyStays] (`notificationHistoryStaysProvider`), also what
/// a wipe that finished leaves in the notification history.
({String title, String body}) wipeOutcomeText(
  AppLocalizations l10n,
  WipeOutcome outcome, {
  bool onStorageFailure = false,
  bool historyStays = false,
}) => switch (outcome) {
  WipeCompleted(:final left, :final iconNotReset) => (
    title: switch (left) {
      WidgetRemains.none => l10n.wipeCompletedTitle,
      WidgetRemains.file => l10n.wipeWidgetFileLeftTitle,
      WidgetRemains.drawing => l10n.wipeWidgetDrawingLeftTitle,
    },
    body: [
      switch (left) {
        WidgetRemains.none => l10n.wipeCompletedBody,
        WidgetRemains.file => l10n.wipeWidgetFileLeftBody,
        WidgetRemains.drawing => l10n.wipeWidgetDrawingLeftBody,
      },
      if (iconNotReset) l10n.wipeIconLeftNote,
      if (historyStays) l10n.notificationHistoryNote,
    ].join(' '),
  ),
  WipeCancelled() => (
    title: l10n.wipeCancelledTitle,
    body: l10n.wipeCancelledBody,
  ),
  WipeNotStarted(failure: KeyStoreUnavailable()) => (
    title: l10n.wipeCancelledTitle,
    body: l10n.wipeKeyUnknownBody,
  ),
  WipeNotStarted(loss: JournalLoss.database) => (
    title: l10n.wipeCancelledTitle,
    body: onStorageFailure
        ? l10n.unreadableNotConfirmedBody
        : '${l10n.unreadableNotConfirmedBody} '
              '${l10n.unreadableNotConfirmedAdvice}',
  ),
  WipeNotStarted(:final failure) => (
    title: l10n.wipeCancelledTitle,
    body: failure == null ? l10n.wipeKeyRecoveredBody : l10n.wipeKeyUnknownBody,
  ),
  WipeUnfinished() => (
    title: l10n.wipeUnfinishedTitle,
    body: '${l10n.wipeUnfinishedBody} ${l10n.wipeUnfinishedAdvice}',
  ),
};

/// The outcome of the last wipe, on the welcome and the failure screens;
/// nothing when there was none.
class WipeOutcomeCard extends ConsumerWidget {
  /// Creates the card.
  const new({this.onStorageFailure = false, super.key});

  /// Whether the screen below is the one of a `StorageFailed`.
  final bool onStorageFailure;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final outcome = ref.watch(lastWipeProvider);
    if (outcome == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final text = wipeOutcomeText(
      AppLocalizations.of(context),
      outcome,
      onStorageFailure: onStorageFailure,
      historyStays: ref.watch(notificationHistoryStaysProvider).value ?? false,
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: Card(
        margin: EdgeInsets.zero,
        color: theme.colorScheme.surfaceContainer,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Semantics(
            container: true,
            liveRegion: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(text.title, style: theme.textTheme.titleMedium),
                const SizedBox(height: 8),
                Text(text.body, style: theme.textTheme.bodyMedium),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Tells the outcome of a wipe that ended back on the tabs, [child], in a
/// dialog, once.
class WipeOutcomeOnTabs extends ConsumerStatefulWidget {
  /// Creates the widget around [child].
  const new({required this.child, super.key});

  /// What it wraps: the tabs.
  final Widget child;

  @override
  ConsumerState<WipeOutcomeOnTabs> createState() => _WipeOutcomeOnTabsState();
}

class _WipeOutcomeOnTabsState extends ConsumerState<WipeOutcomeOnTabs>
    with TellOnTabs<WipeOutcomeOnTabs> {
  @override
  Future<void> tell() async {
    final outcome = ref.read(lastWipeProvider);
    if (outcome == null) return;
    ref.read(lastWipeProvider.notifier).dismiss();
    await showDialog<void>(
      context: context,
      builder: (context) {
        final l10n = AppLocalizations.of(context);
        final text = wipeOutcomeText(l10n, outcome);
        return AlertDialog(
          scrollable: true,
          title: Text(text.title),
          content: Text(text.body),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(MaterialLocalizations.of(context).okButtonLabel),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
