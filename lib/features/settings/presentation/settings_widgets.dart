// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/features/settings/application/settings_providers.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

/// A section heading of the settings, announced as a heading of its own.
class SettingsSectionHeading extends StatelessWidget {
  /// Creates the heading.
  const new(this.text, {super.key});

  /// The localized heading.
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      container: true,
      header: true,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 24, 16, 8),
        child: Text(
          text,
          style: theme.textTheme.titleSmall!.copyWith(
            color: theme.colorScheme.primary,
          ),
        ),
      ),
    );
  }
}

/// A line of status under a setting or above a list: an icon and a text, so
/// the state never depends on color alone.
class SettingsStatusLine extends StatelessWidget {
  /// Creates the line.
  const new({required this.text, this.icon = Icons.error_outline, super.key});

  /// The localized text.
  final String text;

  /// The icon before it.
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ExcludeSemantics(
            child: Icon(icon, size: 20, color: theme.colorScheme.error),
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
    );
  }
}

/// A setting with a fixed set of values, chosen in a dialog
/// (docs/adr/0029-settings-screen.md, "Read failures fail closed and
/// visibly"):
///
/// - while it loads, and when it cannot be read, it shows the value in use
///   and cannot be changed, so nothing overwrites a stored value the app
///   could not see; a failure is said in words;
/// - an invalid stored value is shown as the default in use, with a note;
///   only the user's choice writes a new value;
/// - a failed write is reported and changes nothing.
class SettingChoiceTile<T extends Object> extends ConsumerWidget {
  /// Creates the tile. Give [options], or [optionsFor] when they depend on
  /// the value in use.
  const new({
    required this.settingKey,
    required this.provider,
    required this.title,
    required this.label,
    this.options,
    this.optionsFor,
    this.note,
    super.key,
  }) : assert(
         (options == null) != (optionsFor == null),
         'give options or optionsFor',
       );

  /// The stored key.
  final SettingKey<T> settingKey;

  /// The watched value of [settingKey].
  final ProviderListenable<AsyncValue<SettingRead<T>>> provider;

  /// The localized name of the setting.
  final String title;

  /// The localized name of a value.
  final String Function(T value) label;

  /// The values offered.
  final List<T>? options;

  /// The values offered when the value in use is the argument.
  final List<T> Function(T current)? optionsFor;

  /// A localized explanation shown under the value and in the dialog.
  final String? note;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(provider);
    final read = state.value;
    final current = read?.value ?? settingKey.defaultValue;
    final failed = state.hasError;
    final ready = read != null && !failed;
    return MergeSemantics(
      child: ListTile(
        enabled: ready,
        title: Text(title),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label(current)),
            if (note case final note?) ...[
              const SizedBox(height: 4),
              Text(note),
            ],
            if (failed)
              SettingsStatusLine(text: l10n.settingsReadFailed)
            else if (read?.source == SettingSource.invalid)
              SettingsStatusLine(
                text: l10n.settingsInvalidValue,
                icon: Icons.warning_amber_outlined,
              ),
          ],
        ),
        onTap: ready ? () => _choose(context, ref, read) : null,
      ),
    );
  }

  Future<void> _choose(
    BuildContext context,
    WidgetRef ref,
    SettingRead<T> read,
  ) async {
    final chosen = await showDialog<T>(
      context: context,
      builder: (context) => SettingChoiceDialog<T>(
        title: title,
        note: note,
        options: options ?? optionsFor!(read.value),
        selected: read.value,
        label: label,
      ),
    );
    if (chosen == null || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final failure = AppLocalizations.of(context).settingsSaveFailed;
    // The setting may have failed, or changed, while the dialog was open:
    // write only over a value read successfully just now, not over the old
    // one that a reload keeps.
    final latest = ref.read(provider);
    final current = latest.value;
    if (latest.isLoading || latest.hasError || current == null) {
      messenger.showSnackBar(SnackBar(content: Text(failure)));
      return;
    }
    if (chosen == current.value && current.source == SettingSource.stored) {
      return;
    }
    try {
      await ref.read(settingsRepositoryProvider).write(settingKey, chosen);
    } on Object {
      messenger.showSnackBar(SnackBar(content: Text(failure)));
    }
  }
}

/// The dialog of a setting with a fixed set of values, closed with the value
/// the user taps, also the one already selected, or with none.
class SettingChoiceDialog<T extends Object> extends StatelessWidget {
  /// Creates the dialog.
  const new({
    required this.title,
    required this.options,
    required this.selected,
    required this.label,
    this.note,
    this.picture,
    super.key,
  });

  /// The localized name of the setting.
  final String title;

  /// A localized explanation above the options.
  final String? note;

  /// The values offered.
  final List<T> options;

  /// The value in use.
  final T selected;

  /// The localized name of a value.
  final String Function(T value) label;

  /// A picture of a value, after its name and never instead of it.
  final Widget Function(T value)? picture;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Semantics(header: true, child: Text(title)),
      contentPadding: const EdgeInsets.symmetric(vertical: 16),
      content: SingleChildScrollView(
        child: RadioGroup<T>(
          groupValue: selected,
          onChanged: (value) => Navigator.of(context).pop(value),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (note case final note?)
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
                  child: Text(note),
                ),
              // A tile, not a RadioListTile: tapping the value already
              // selected must still choose it, to replace an invalid one.
              for (final option in options)
                MergeSemantics(
                  child: ListTile(
                    leading: IgnorePointer(child: Radio<T>(value: option)),
                    title: Text(label(option)),
                    trailing: picture?.call(option),
                    onTap: () => Navigator.of(context).pop(option),
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
        ),
      ],
    );
  }
}

/// A setting that is on or off, with a switch. It follows the rules of
/// [SettingChoiceTile] (docs/adr/0029-settings-screen.md, "Read failures
/// fail closed and visibly"): disabled while it loads and when it cannot be
/// read, showing the value in use; an invalid stored value shows the
/// default with a note; a failed write is reported and changes nothing.
///
/// Give [whenUnknown] when the app does not use the default while the value
/// is not known: while it loads, or when it is invalid or cannot be read.
class SettingSwitchTile extends ConsumerWidget {
  /// Creates the tile.
  const new({
    required this.settingKey,
    required this.provider,
    required this.title,
    this.subtitle,
    this.whenUnknown,
    this.beforeWrite,
    super.key,
  });

  /// The stored key.
  final SettingKey<bool> settingKey;

  /// The watched value of [settingKey].
  final ProviderListenable<AsyncValue<SettingRead<bool>>> provider;

  /// The localized name of the setting.
  final String title;

  /// A localized explanation under the title.
  final String? subtitle;

  /// What is in use while the value loads and when it is invalid or cannot
  /// be read, and the localized notes that say so in the last two cases; the
  /// value read before or the default, and the general notes, when null.
  final ({bool value, String invalid, String readFailed})? whenUnknown;

  /// Called with the user's choice just before it is stored, for what must
  /// not go on once the switch shows it.
  final void Function(bool value)? beforeWrite;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(provider);
    final read = state.value;
    final failed = state.hasError;
    // A reload keeps the old value, which may no longer hold.
    final ready = read != null && !failed && !state.isLoading;
    final invalid = read?.source == SettingSource.invalid;
    final inUse = read?.value ?? settingKey.defaultValue;
    return SwitchListTile(
      value: ready && !invalid ? inUse : whenUnknown?.value ?? inUse,
      onChanged: ready ? (value) => _write(context, ref, value) : null,
      // The thumb shows a mark too, so the state never depends on color.
      thumbIcon: WidgetStateProperty.resolveWith(
        (states) => Icon(
          states.contains(WidgetState.selected) ? Icons.check : Icons.close,
        ),
      ),
      title: Text(title),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (subtitle case final subtitle?) Text(subtitle),
          if (failed)
            SettingsStatusLine(
              text: whenUnknown?.readFailed ?? l10n.settingsReadFailed,
            )
          else if (invalid)
            SettingsStatusLine(
              text: whenUnknown?.invalid ?? l10n.settingsInvalidValue,
              icon: Icons.warning_amber_outlined,
            ),
        ],
      ),
    );
  }

  Future<void> _write(BuildContext context, WidgetRef ref, bool value) async {
    final messenger = ScaffoldMessenger.of(context);
    final failure = AppLocalizations.of(context).settingsSaveFailed;
    // Write only over a value read successfully just now: a tap can come
    // before the switch shows that a reload began.
    final latest = ref.read(provider);
    if (latest.isLoading || latest.hasError || latest.value == null) {
      messenger.showSnackBar(SnackBar(content: Text(failure)));
      return;
    }
    beforeWrite?.call(value);
    try {
      await ref.read(settingsRepositoryProvider).write(settingKey, value);
    } on Object {
      messenger.showSnackBar(SnackBar(content: Text(failure)));
    }
  }
}
