// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/theme/figure_styles.dart';
import 'package:zadrya/features/dataset/application/dataset_settings.dart';
import 'package:zadrya/features/dataset/application/dataset_update.dart';
import 'package:zadrya/features/dataset/presentation/dataset_update_prompt.dart';
import 'package:zadrya/features/settings/application/settings_providers.dart';
import 'package:zadrya/features/settings/presentation/settings_widgets.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

/// The "Substance data" section of Settings: the active dataset, the
/// automatic update checks switch, "Check now" and the restore action
/// (docs/adr/0046-dataset-update-flow.md).
class DatasetSettingsSection extends ConsumerWidget {
  /// Creates the section.
  const new({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(datasetSettingsProvider);
    // hasError first: an error that follows data keeps the old value.
    final details = state.hasError ? null : state.value;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // The section is one child of the settings list: each part needs
        // its own semantics node, as the list gives its direct children.
        Semantics(
          container: true,
          child: SettingsSectionHeading(l10n.datasetSettingsSection),
        ),
        if (state.hasError)
          Semantics(
            container: true,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: SettingsStatusLine(text: l10n.datasetSettingsReadFailed),
            ),
          )
        else if (details != null) ...[
          if (details.fallback case final notice?) _FallbackNotice(notice),
          ..._details(context, l10n, details),
        ],
        SettingSwitchTile(
          settingKey: SettingKey.datasetUpdatesEnabled,
          provider: datasetUpdatesEnabledSettingProvider,
          title: l10n.datasetSettingsAutoTitle,
          subtitle: l10n.datasetSettingsAutoSubtitle,
          beforeWrite: (on) {
            if (!on) {
              ref.read(datasetUpdateProvider.notifier).automaticChecksOff();
            }
          },
        ),
        const _CheckNow(),
        MergeSemantics(
          child: ListTile(
            leading: const Icon(Icons.restore),
            title: Text(l10n.datasetSettingsRestoreTitle),
            subtitle: Text(l10n.datasetSettingsRestoreSubtitle),
            onTap: () => _restore(context, ref),
          ),
        ),
      ],
    );
  }

  List<Widget> _details(
    BuildContext context,
    AppLocalizations l10n,
    DatasetDetails details,
  ) {
    final tag = Localizations.localeOf(context).toLanguageTag();
    final unknown = l10n.datasetSettingsUnknown;
    final installed = details.installedAt;
    final lastCheck = details.lastCheckAt;
    return [
      _Detail(
        label: l10n.datasetSettingsVersion,
        value: details.version ?? unknown,
      ),
      _Detail(
        label: l10n.datasetSettingsSource,
        value: switch (details.origin) {
          DatasetOrigin.bundled => l10n.datasetSettingsSourceBundled,
          DatasetOrigin.downloaded => l10n.datasetSettingsSourceDownloaded,
          DatasetOrigin.unknown => unknown,
        },
      ),
      // No longer recorded once another dataset waits for the next start.
      if (!details.waiting)
        _Detail(
          label: l10n.datasetSettingsInstalled,
          value: installed == null
              ? unknown
              : DateFormat.yMMMd(tag).format(installed.toLocal()),
        ),
      _Detail(
        label: l10n.datasetSettingsLastCheck,
        value: lastCheck != null
            ? DateFormat.yMMMd(tag).add_jm().format(lastCheck.toLocal())
            // Without a row, a missing check is unknown, not "never".
            : details.recorded
            ? l10n.datasetSettingsNever
            : unknown,
      ),
    ];
  }

  Future<void> _restore(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Semantics(
          header: true,
          child: Text(l10n.datasetSettingsRestoreDialogTitle),
        ),
        content: Text(l10n.datasetSettingsRestoreDialogBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.datasetSettingsRestoreConfirm),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    String message;
    try {
      await ref.read(datasetSettingsProvider.notifier).restoreBundled();
      message = l10n.datasetSettingsRestoreDone;
    } on Object {
      message = l10n.datasetSettingsRestoreFailed;
    }
    // Over any other message, such as an offer to use the deleted download.
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}

/// A detail of the active dataset: a label and its value, read together.
class _Detail extends StatelessWidget {
  const new({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: theme.textTheme.bodyMedium!.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            Text(value, style: FigureStyles.tabular(theme.textTheme.bodyLarge)),
          ],
        ),
      ),
    );
  }
}

/// Why this start uses the bundled dataset: an icon and words, never color
/// alone. The expected case after an app update is said calmly.
class _FallbackNotice extends StatelessWidget {
  const new(this.notice);

  final FallbackNotice notice;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final text = switch (notice) {
      FallbackNotice.newerBundled => l10n.datasetSettingsNewerBundled,
      FallbackNotice.missing => l10n.datasetSettingsFallbackMissing,
      FallbackNotice.notVerified => l10n.datasetSettingsFallbackNotVerified,
      FallbackNotice.incompatible => l10n.datasetSettingsFallbackIncompatible,
      FallbackNotice.unreadable => l10n.datasetSettingsFallbackUnreadable,
    };
    final expected = notice.isExpected;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: MergeSemantics(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ExcludeSemantics(
              child: Icon(
                expected ? Icons.info_outline : Icons.warning_amber_outlined,
                size: 20,
                color: expected
                    ? theme.colorScheme.primary
                    : theme.colorScheme.error,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                text,
                style: theme.textTheme.bodyMedium!.copyWith(
                  color: theme.colorScheme.onSurface,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// "Check now", its progress and cancel, the outcome of the last check the
/// user asked for, and a dataset that is ready for the next start
/// (docs/adr/0046-dataset-update-flow.md).
class _CheckNow extends ConsumerWidget {
  const new();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final update = ref.watch(datasetUpdateProvider);
    final phase = update.phase;
    final result = update.quiet ? null : update.result;
    final ready = update.ready;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MergeSemantics(
          child: ListTile(
            leading: const Icon(Icons.sync),
            title: Text(l10n.datasetUpdateCheckNowTitle),
            subtitle: Text(l10n.datasetUpdateCheckNowSubtitle),
            enabled: phase == null,
            onTap: phase == null ? () => _checkNow(context, ref) : null,
          ),
        ),
        if (phase != null) _Progress(phase),
        if (phase == null && result != null && !result.outcome.isNewDataset)
          _StatusNote(
            icon: switch (result.outcome) {
              UpdateCheckOutcome.upToDate => Icons.check_circle_outline,
              // As the fallback notice says it.
              UpdateCheckOutcome.notVerified => Icons.warning_amber_outlined,
              _ => Icons.info_outline,
            },
            text: updateOutcomeText(l10n, result),
          ),
        if (ready != null)
          _StatusNote(
            icon: Icons.download_done,
            text: l10n.datasetUpdateReady('$ready'),
            action: TextButton(
              // A running check may be replacing it.
              onPressed: phase != null
                  ? null
                  : () => unawaited(
                      useNewDataset(
                        ProviderScope.containerOf(context, listen: false),
                        l10n,
                        ScaffoldMessenger.of(context),
                      ),
                    ),
              child: Text(l10n.datasetUpdateUseNow),
            ),
          ),
      ],
    );
  }

  Future<void> _checkNow(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final container = ProviderScope.containerOf(context, listen: false);
    final result = await ref.read(datasetUpdateProvider.notifier).checkNow();
    final version = result?.version;
    if (result == null || !result.outcome.isNewDataset || version == null) {
      return;
    }
    // Already in use, or replaced by a restore.
    if (container.read(datasetUpdateProvider).ready != version) return;
    // The user may have left Settings while it downloaded: a dialog would
    // then interrupt something else, such as logging an ingestion.
    if (!context.mounted ||
        !TickerMode.getValuesNotifier(context).value.enabled) {
      showNewDatasetReady(container, l10n, messenger);
      return;
    }
    if (await showUseNewDatasetDialog(context, version)) {
      await useNewDataset(container, l10n, messenger);
    }
  }
}

/// What a running check does, with a cancel button until the verification
/// starts. The progress is indeterminate: the phase says where it is.
class _Progress extends ConsumerWidget {
  const new(this.phase);

  final UpdatePhase phase;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final text = switch (phase) {
      UpdatePhase.checking => l10n.datasetUpdateChecking,
      UpdatePhase.downloading => l10n.datasetUpdateDownloading,
      UpdatePhase.verifying => l10n.datasetUpdateVerifying,
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(liveRegion: true, child: Text(text)),
          const SizedBox(height: 8),
          // The text above says it already.
          const ExcludeSemantics(child: LinearProgressIndicator()),
          if (phase != UpdatePhase.verifying)
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: TextButton(
                onPressed: ref.read(datasetUpdateProvider.notifier).cancel,
                child: Text(
                  MaterialLocalizations.of(context).cancelButtonLabel,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// A line about the update checks: an icon and words, never color alone,
/// announced when it appears.
class _StatusNote extends StatelessWidget {
  const new({required this.icon, required this.text, this.action});

  final IconData icon;
  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            liveRegion: true,
            child: MergeSemantics(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ExcludeSemantics(
                    child: Icon(
                      icon,
                      size: 20,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      text,
                      style: theme.textTheme.bodyMedium!.copyWith(
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (action case final action?)
            Align(alignment: AlignmentDirectional.centerEnd, child: action),
        ],
      ),
    );
  }
}
