// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/widgets/route_leave.dart';
import 'package:zadrya/features/backup/application/import_flow.dart';
import 'package:zadrya/features/backup/presentation/backup_widgets.dart';
import 'package:zadrya/features/backup/presentation/import_labels.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

/// Asks for the password of an encrypted file (UC-12), with the protection of
/// ADR 0039 for its whole life: the import screen pushes it on the root
/// navigator, and it has no route.
///
/// It closes by itself once the file no longer needs a password. Leaving it
/// before that cancels the import.
class ImportPasswordScreen extends ConsumerStatefulWidget {
  /// Creates the screen.
  const new({super.key});

  @override
  ConsumerState<ImportPasswordScreen> createState() => _PasswordState();
}

class _PasswordState extends ConsumerState<ImportPasswordScreen>
    with RouteLeave<ImportPasswordScreen> {
  final _password = TextEditingController();
  late final ImportFlow _flow;
  late final ProviderSubscription<ImportFlowState> _subscription;
  late ImportFlowState _shown;
  bool _visible = false;
  bool _unprotected = false;

  @override
  void initState() {
    super.initState();
    _flow = ref.read(importFlowProvider.notifier);
    // Not ref.listen: a hidden widget would hear of a change late.
    _subscription = ProviderScope.containerOf(
      context,
      listen: false,
    ).listen(importFlowProvider, (_, next) => _follow(next));
    _shown = _subscription.read();
  }

  @override
  void dispose() {
    _subscription.close();
    _password
      ..clear()
      ..dispose();
    super.dispose();
  }

  static bool _needsPassword(ImportFlowState state) =>
      state is ImportFlowPassword || state is ImportFlowDecrypting;

  @override
  void onLeave() {
    // Not when it closes because the file is open, or refused.
    if (_needsPassword(_shown)) unawaited(Future.microtask(_flow.cancel));
  }

  // Not async, so that nothing here holds the password while it is tried.
  void _submit() {
    final password = _password.text;
    if (password.isEmpty) return;
    FocusManager.instance.primaryFocus?.unfocus();
    _password.clear();
    unawaited(_flow.submitPassword(password));
  }

  void _follow(ImportFlowState state) {
    if (hasLeft) return;
    _shown = state;
    if (_needsPassword(state)) {
      setState(() {});
    } else if (ModalRoute.of(context)?.isCurrent ?? false) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return PasswordScaffold(
      title: l10n.importPasswordTitle,
      onUnprotected: () => setState(() => _unprotected = true),
      body: switch (_shown) {
        ImportFlowPassword(:final attemptsLeft, :final problem) =>
          SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (problem != null) ...[
                  Semantics(
                    container: true,
                    liveRegion: true,
                    child: NoticeLine(
                      icon: Icons.error_outline,
                      text: importPasswordProblemText(l10n, problem),
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
                if (_unprotected) ...[
                  NoticeLine(
                    icon: Icons.visibility_outlined,
                    text: l10n.exportPasswordUnprotected,
                  ),
                  const SizedBox(height: 16),
                ],
                Text(l10n.importPasswordIntro),
                const SizedBox(height: 12),
                Text(l10n.importPasswordAttempts(attemptsLeft)),
                const SizedBox(height: 24),
                PasswordField(
                  controller: _password,
                  visible: _visible,
                  label: l10n.exportPasswordLabel,
                  action: TextInputAction.done,
                  onSubmitted: _submit,
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(l10n.exportPasswordShow),
                  value: _visible,
                  onChanged: (value) => setState(() => _visible = value),
                ),
                const SizedBox(height: 16),
                ValueListenableBuilder(
                  valueListenable: _password,
                  // An empty password would only waste an attempt.
                  builder: (context, value, _) => FilledButton(
                    onPressed: value.text.isEmpty ? null : _submit,
                    child: Text(l10n.importPasswordOpen),
                  ),
                ),
              ],
            ),
          ),
        // Also while the screen closes.
        _ => BackupProgressView(
          text: l10n.importStageDecrypting,
          onCancel: () {
            if (!hasLeft) Navigator.of(context).pop();
          },
        ),
      },
    );
  }
}
