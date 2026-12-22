// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/platform/secure_screen.dart';
import 'package:zadrya/core/widgets/route_leave.dart';
import 'package:zadrya/features/backup/application/export_service.dart';
import 'package:zadrya/features/backup/domain/password_strength.dart';
import 'package:zadrya/features/backup/presentation/export_run.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

/// The largest scale an [AppBar] gives its title: `_kMaxTitleTextScaleFactor`
/// in `app_bar.dart` of material_ui 1.12.0, which is private.
const _maxTitleTextScale = 1.34;

/// Asks for the password of an encrypted export and makes it (UC-11,
/// docs/adr/0045-export-flow-and-plain-json-warning.md).
///
/// The screenshot protection (ADR 0039) lasts exactly as long as this
/// screen, so push it on the root navigator, never inside a tab: a tab keeps
/// its screens while another one is shown.
class ExportPasswordScreen extends ConsumerStatefulWidget {
  /// Creates the screen.
  const new({super.key});

  @override
  ConsumerState<ExportPasswordScreen> createState() => _PasswordState();
}

class _PasswordState extends ConsumerState<ExportPasswordScreen>
    with RouteLeave<ExportPasswordScreen>, ExportRun<ExportPasswordScreen> {
  final _password = TextEditingController();
  final _confirmation = TextEditingController();
  bool _visible = false;
  bool _submitted = false;
  bool _unprotected = false;

  @override
  void dispose() {
    // A share sheet that never answers keeps this object in memory, waiting
    // in [_export]: it must not keep the password with it (ADR 0045).
    _password
      ..clear()
      ..dispose();
    _confirmation
      ..clear()
      ..dispose();
    super.dispose();
  }

  bool get _longEnough => passwordMeetsMinimum(_password.text);

  bool get _matches => _password.text == _confirmation.text;

  /// Said once the button was pressed, or as soon as what is typed can no
  /// longer become the same password.
  bool get _showMismatch =>
      !_matches &&
      (_submitted || !_password.text.startsWith(_confirmation.text));

  Future<void> _export() async {
    setState(() => _submitted = true);
    if (!_longEnough || !_matches) return;
    FocusManager.instance.primaryFocus?.unfocus();
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context);
    final result = await runExport(EncryptedExport(_password.text));
    if (exportResultMessage(l10n, result) case final message?) {
      messenger.showSnackBar(SnackBar(content: Text(message)));
    }
    if (result is ExportShared && mounted) {
      _password.clear();
      _confirmation.clear();
      // Never another page than this one.
      if (ModalRoute.of(context)?.isCurrent ?? false) {
        Navigator.of(context).pop();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final failure = exportFailure;
    final titleSize = theme.textTheme.titleLarge!.fontSize!;
    // From the size of the title: Android scales large sizes less.
    final titleScale =
        MediaQuery.textScalerOf(context)
            .clamp(minScaleFactor: 1, maxScaleFactor: _maxTitleTextScale)
            .scale(titleSize) /
        titleSize;
    return SecureScreenScope(
      onError: (_) => setState(() => _unprotected = true),
      child: Scaffold(
        appBar: AppBar(
          // Room for a title of two lines, at the largest scale that the app
          // bar gives its title: the Spanish one is long. In whole pixels, so
          // that the lines below stay sharp.
          toolbarHeight: (kToolbarHeight * titleScale).ceilToDouble(),
          title: Semantics(
            header: true,
            child: Text(l10n.exportPasswordTitle, softWrap: true, maxLines: 2),
          ),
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
                        ExportFailureView(failure, encrypted: true),
                      if (_unprotected) ...[
                        _NoticeLine(
                          icon: Icons.visibility_outlined,
                          text: l10n.exportPasswordUnprotected,
                        ),
                        const SizedBox(height: 16),
                      ],
                      _NoticeLine(
                        icon: Icons.warning_amber_outlined,
                        text: l10n.exportPasswordNoRecovery,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        l10n.exportPasswordSameWay,
                        style: theme.textTheme.bodyMedium!.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 24),
                      _PasswordField(
                        controller: _password,
                        visible: _visible,
                        label: l10n.exportPasswordLabel,
                        helper: l10n.exportPasswordHelper(minimumPasswordRunes),
                        error: _submitted && !_longEnough
                            ? l10n.exportPasswordTooShort(minimumPasswordRunes)
                            : null,
                        action: TextInputAction.next,
                        onChanged: () => setState(() {}),
                      ),
                      if (_password.text.isNotEmpty)
                        _StrengthLine(estimatePasswordStrength(_password.text)),
                      const SizedBox(height: 16),
                      _PasswordField(
                        controller: _confirmation,
                        visible: _visible,
                        label: l10n.exportPasswordConfirmLabel,
                        error: _showMismatch
                            ? l10n.exportPasswordMismatch
                            : null,
                        action: TextInputAction.done,
                        onChanged: () => setState(() {}),
                      ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(l10n.exportPasswordShow),
                        value: _visible,
                        onChanged: (value) => setState(() => _visible = value),
                      ),
                      const SizedBox(height: 16),
                      FilledButton(
                        onPressed: () => unawaited(_export()),
                        child: Text(l10n.exportEncryptedAction),
                      ),
                    ],
                  ),
                ),
        ),
      ),
    );
  }
}

/// A password field that nothing learns from or corrects, shown or not
/// (ADR 0039, "Protecting the password screens").
class _PasswordField extends StatelessWidget {
  const new({
    required this.controller,
    required this.visible,
    required this.label,
    required this.error,
    required this.action,
    required this.onChanged,
    this.helper,
  });

  final TextEditingController controller;
  final bool visible;
  final String label;
  final String? helper;
  final String? error;
  final TextInputAction action;
  final VoidCallback onChanged;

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
    onChanged: (_) => onChanged(),
  );
}

/// The strength level in words, with an icon: never color alone (ADR 0047).
class _StrengthLine extends StatelessWidget {
  const new(this.strength);

  final PasswordStrength strength;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final (icon, text) = switch (strength) {
      PasswordStrength.tooShort => (
        Icons.remove_circle_outline,
        l10n.exportStrengthTooShort,
      ),
      PasswordStrength.weak => (
        Icons.warning_amber_outlined,
        l10n.exportStrengthWeak,
      ),
      PasswordStrength.fair => (Icons.shield_outlined, l10n.exportStrengthFair),
      PasswordStrength.strong => (
        Icons.check_circle_outline,
        l10n.exportStrengthStrong,
      ),
      PasswordStrength.veryStrong => (
        Icons.verified_outlined,
        l10n.exportStrengthVeryStrong,
      ),
    };
    return Semantics(
      container: true,
      liveRegion: true,
      child: Padding(
        padding: const EdgeInsets.only(top: 12),
        child: _NoticeLine(icon: icon, text: text),
      ),
    );
  }
}

/// An icon and a text.
class _NoticeLine extends StatelessWidget {
  const new({required this.icon, required this.text});

  final IconData icon;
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
