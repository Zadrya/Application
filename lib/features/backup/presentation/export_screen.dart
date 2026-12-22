// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/widgets/route_leave.dart';
import 'package:zadrya/features/backup/application/export_service.dart';
import 'package:zadrya/features/backup/presentation/export_password_screen.dart';
import 'package:zadrya/features/backup/presentation/export_run.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

/// Settings > Export (UC-11): the encrypted export first, the plain one only
/// after its warning (docs/adr/0045-export-flow-and-plain-json-warning.md).
class ExportScreen extends ConsumerStatefulWidget {
  /// Creates the screen.
  const new({super.key});

  @override
  ConsumerState<ExportScreen> createState() => _ExportScreenState();
}

class _ExportScreenState extends ConsumerState<ExportScreen>
    with RouteLeave<ExportScreen>, ExportRun<ExportScreen> {
  /// Opens the password screen over the tabs, so that the screenshot
  /// protection never stays on behind another tab (ADR 0045).
  Future<void> _encrypted() => Navigator.of(
    context,
    rootNavigator: true,
  ).push(MaterialPageRoute<void>(builder: (_) => const ExportPasswordScreen()));

  Future<void> _plain() async {
    final choice = await showDialog<_PlainChoice>(
      context: context,
      builder: (_) => const _PlainWarningDialog(),
    );
    if (!mounted) return;
    switch (choice) {
      case null:
        return;
      case _PlainChoice.encrypt:
        await _encrypted();
      case _PlainChoice.plain:
        final messenger = ScaffoldMessenger.of(context);
        final l10n = AppLocalizations.of(context);
        final result = await runExport(const PlainExport());
        if (exportResultMessage(l10n, result) case final message?) {
          messenger.showSnackBar(SnackBar(content: Text(message)));
        }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final failure = exportFailure;
    return Scaffold(
      appBar: AppBar(
        title: Semantics(header: true, child: Text(l10n.exportTitle)),
      ),
      body: SafeArea(
        child: isExporting
            ? ExportProgressView(stage: exportStage, onCancel: cancelExport)
            : SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (failure != null)
                      ExportFailureView(failure, encrypted: false),
                    Text(l10n.exportIntro, style: theme.textTheme.bodyLarge),
                    const SizedBox(height: 24),
                    _Choice(
                      icon: Icons.lock_outline,
                      title: l10n.exportEncryptedTitle,
                      body: l10n.exportEncryptedBody,
                    ),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: () => unawaited(_encrypted()),
                      child: Text(l10n.exportEncryptedAction),
                    ),
                    const SizedBox(height: 32),
                    _Choice(
                      icon: Icons.lock_open_outlined,
                      title: l10n.exportPlainTitle,
                      body: l10n.exportPlainBody,
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton(
                      // Large text wraps: keep it off the border.
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 24,
                          vertical: 8,
                        ),
                      ),
                      onPressed: () => unawaited(_plain()),
                      child: Text(
                        l10n.exportPlainAction,
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}

/// One kind of file: its name as a heading, and what it means.
class _Choice extends StatelessWidget {
  const new({required this.icon, required this.title, required this.body});

  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ExcludeSemantics(
          child: Icon(icon, color: theme.colorScheme.onSurfaceVariant),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: Text(title, style: theme.textTheme.titleMedium),
              ),
              const SizedBox(height: 4),
              Text(
                body,
                style: theme.textTheme.bodyMedium!.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

enum _PlainChoice { encrypt, plain }

/// The warning before a plain export, shown every time with its box clear
/// (ADR 0045, "The plain JSON warning").
class _PlainWarningDialog extends StatefulWidget {
  const new();

  @override
  State<_PlainWarningDialog> createState() => _PlainWarningDialogState();
}

class _PlainWarningDialogState extends State<_PlainWarningDialog> {
  bool _understood = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AlertDialog(
      scrollable: true,
      icon: const Icon(Icons.warning_amber_outlined),
      title: Semantics(header: true, child: Text(l10n.exportWarningTitle)),
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.exportWarningBody),
          const SizedBox(height: 8),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            title: Text(l10n.exportWarningUnderstand),
            value: _understood,
            onChanged: (value) => setState(() => _understood = value ?? false),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _understood
              ? () => Navigator.of(context).pop(_PlainChoice.plain)
              : null,
          child: Text(l10n.exportWarningConfirm, textAlign: TextAlign.center),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_PlainChoice.encrypt),
          child: Text(l10n.exportWarningEncrypt),
        ),
      ],
    );
  }
}
