// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/theme/figure_styles.dart';
import 'package:zadrya/features/dataset/application/dataset_settings.dart';
import 'package:zadrya/features/settings/application/settings_providers.dart';
import 'package:zadrya/features/settings/presentation/settings_widgets.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

/// The "Substance data" section of Settings: the active dataset, the
/// automatic update checks switch and the restore action
/// (docs/adr/0046-dataset-update-flow.md). It has no network code.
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
        ),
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
    messenger.showSnackBar(SnackBar(content: Text(message)));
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
