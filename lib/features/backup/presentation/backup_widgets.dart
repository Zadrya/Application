// SPDX-License-Identifier: GPL-3.0-or-later

/// What the export and import screens share.
library;

import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/platform/secure_screen.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

/// The largest scale an [AppBar] gives its title: `_kMaxTitleTextScaleFactor`
/// in `app_bar.dart` of material_ui 1.12.0, which is private.
const _maxTitleTextScale = 1.34;

/// The page of a password screen, protected from screenshots and the app
/// switcher for exactly as long as it exists (ADR 0039, "Protecting the
/// password screens"). So push it on the root navigator, never inside a tab: a
/// tab keeps its screens while another one is shown.
class PasswordScaffold extends StatelessWidget {
  /// Creates the page.
  const new({
    required this.title,
    required this.body,
    required this.onUnprotected,
    super.key,
  });

  /// The title of the page.
  final String title;

  /// What it holds.
  final Widget body;

  /// Called when the protection could not be turned on.
  final VoidCallback onUnprotected;

  @override
  Widget build(BuildContext context) {
    final titleSize = Theme.of(context).textTheme.titleLarge!.fontSize!;
    // From the size of the title: Android scales large sizes less.
    final titleScale =
        MediaQuery.textScalerOf(context)
            .clamp(minScaleFactor: 1, maxScaleFactor: _maxTitleTextScale)
            .scale(titleSize) /
        titleSize;
    return SecureScreenScope(
      onError: (_) => onUnprotected(),
      child: Scaffold(
        appBar: AppBar(
          // Room for a title of two lines, at the largest scale that the app
          // bar gives its title: the Spanish ones are long. In whole pixels, so
          // that the lines below stay sharp.
          toolbarHeight: (kToolbarHeight * titleScale).ceilToDouble(),
          title: Semantics(
            header: true,
            child: Text(title, softWrap: true, maxLines: 2),
          ),
        ),
        body: SafeArea(child: body),
      ),
    );
  }
}

/// A password field that nothing learns from or corrects, shown or not
/// (ADR 0039, "Protecting the password screens").
class PasswordField extends StatelessWidget {
  /// Creates the field.
  const new({
    required this.controller,
    required this.visible,
    required this.label,
    required this.action,
    this.error,
    this.helper,
    this.onChanged,
    this.onSubmitted,
    super.key,
  });

  /// Holds what is typed.
  final TextEditingController controller;

  /// Whether the password is shown.
  final bool visible;

  /// The name of the field.
  final String label;

  /// Help below it.
  final String? helper;

  /// What is wrong with what is typed.
  final String? error;

  /// What the keyboard's action key does.
  final TextInputAction action;

  /// Called when the text changes.
  final VoidCallback? onChanged;

  /// Called by the keyboard's action key.
  final VoidCallback? onSubmitted;

  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    obscureText: !visible,
    autocorrect: false,
    enableSuggestions: false,
    enableIMEPersonalizedLearning: false,
    // Without these, iOS would change quotes and dashes while shown.
    smartDashesType: SmartDashesType.disabled,
    smartQuotesType: SmartQuotesType.disabled,
    autofillHints: null,
    textInputAction: action,
    decoration: InputDecoration(
      labelText: label,
      helperText: helper,
      helperMaxLines: 8,
      errorText: error,
      errorMaxLines: 8,
    ),
    onChanged: (_) => onChanged?.call(),
    onSubmitted: (_) => onSubmitted?.call(),
  );
}

/// An icon and a text.
class NoticeLine extends StatelessWidget {
  /// Creates the line.
  const new({required this.icon, required this.text, super.key});

  /// Repeats what [text] says; screen readers skip it.
  final IconData icon;

  /// The notice.
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ExcludeSemantics(
          child: Icon(icon, size: 20, color: theme.colorScheme.primary),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            text,
            style: theme.textTheme.bodyMedium!.copyWith(
              color: theme.colorScheme.onSurface,
            ),
          ),
        ),
      ],
    );
  }
}

/// Work under way: what it does in words, an indicator and, while it can be
/// stopped, Cancel.
class BackupProgressView extends StatelessWidget {
  /// Creates the view.
  const new({required this.text, required this.onCancel, super.key});

  /// What is happening.
  final String text;

  /// Stops the work; null when it cannot be stopped.
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const ExcludeSemantics(child: CircularProgressIndicator()),
          const SizedBox(height: 24),
          Semantics(
            container: true,
            liveRegion: true,
            child: Text(
              text,
              style: Theme.of(context).textTheme.bodyLarge,
              textAlign: TextAlign.center,
            ),
          ),
          if (onCancel != null) ...[
            const SizedBox(height: 24),
            OutlinedButton(
              onPressed: onCancel,
              child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
            ),
          ],
        ],
      ),
    ),
  );
}

/// Why something stopped: an icon, a title, a text and what follows it.
class BackupFailureView extends StatelessWidget {
  /// Creates the view.
  const new({
    required this.title,
    required this.body,
    this.details = const [],
    super.key,
  });

  /// What did not happen.
  final String title;

  /// Why, and what to do.
  final String body;

  /// Lines below, such as counts.
  final List<String> details;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = theme.textTheme.bodyMedium!.copyWith(
      color: theme.colorScheme.onSurface,
    );
    return Semantics(
      container: true,
      liveRegion: true,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 24),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ExcludeSemantics(
              child: Icon(Icons.error_outline, color: theme.colorScheme.error),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: theme.textTheme.titleMedium),
                  const SizedBox(height: 4),
                  Text(body, style: style),
                  for (final line in details)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(line, style: style),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// [count] rows of [table], a table of schema v1.
String rowsOfTable(AppLocalizations l10n, String table, int count) =>
    switch (table) {
      'experience' => l10n.exportRowsExperiences(count),
      'ingestion' => l10n.exportRowsIngestions(count),
      'shulgin_rating' => l10n.exportRowsRatings(count),
      'timed_note' => l10n.exportRowsNotes(count),
      'custom_substance' => l10n.exportRowsSubstances(count),
      'custom_unit' => l10n.exportRowsUnits(count),
      'substance_color' => l10n.exportRowsColors(count),
      'reminder' => l10n.exportRowsReminders(count),
      _ => l10n.exportRowsOther(count),
    };
