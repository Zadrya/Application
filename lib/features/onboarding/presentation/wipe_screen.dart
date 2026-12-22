// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/features/onboarding/application/launch_controller.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

/// Opens the wipe of all data (UC-14) over everything, on the root navigator,
/// from Settings or from the failure screen of a lost key
/// (docs/adr/0043-wiping-all-data.md, "The screen").
///
/// [onExport] leads to the export; without it the screen says that the
/// journal cannot be opened, so it cannot be exported.
Future<void> openWipeScreen(BuildContext context, {VoidCallback? onExport}) =>
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(builder: (_) => WipeScreen(onExport: onExport)),
    );

/// Says what the wipe deletes and what it cannot, offers the export, and asks
/// for both confirmations of UC-14: a long press, then the typed word.
///
/// Until then nothing happens, and Back leaves. Once confirmed the screen
/// closes and `LaunchController.wipeAllData` takes over: the launch leaves
/// the tabs, `SetupScreen` shows the progress, and the outcome is told where
/// the start ends (`lastWipeProvider`).
class WipeScreen extends ConsumerStatefulWidget {
  /// Creates the screen.
  const new({this.onExport, super.key});

  /// Opens the export, once this screen has closed; null when the journal
  /// cannot be opened, so that there is nothing to export.
  final VoidCallback? onExport;

  @override
  ConsumerState<WipeScreen> createState() => _WipeScreenState();
}

class _WipeScreenState extends ConsumerState<WipeScreen> {
  final _word = TextEditingController();
  bool _held = false;
  bool _tappedOnly = false;

  @override
  void dispose() {
    _word.dispose();
    super.dispose();
  }

  void _wipe() {
    final controller = ref.read(launchControllerProvider.notifier);
    // Closed first: over the failure screen nothing else would close it.
    Navigator.of(context).pop();
    unawaited(controller.wipeAllData());
  }

  void _export() {
    Navigator.of(context).pop();
    widget.onExport!();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Semantics(header: true, child: Text(l10n.settingsWipe)),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(l10n.wipeIntro, style: theme.textTheme.bodyLarge),
              _Heading(l10n.wipeDeletedTitle),
              _Bullet(l10n.wipeDeletedJournal),
              _Bullet(l10n.wipeDeletedSettings),
              _Bullet(l10n.wipeDeletedKey),
              _Bullet(l10n.wipeDeletedFiles),
              _Heading(l10n.wipeKeptTitle),
              _Bullet(l10n.wipeKeptExports),
              _Bullet(l10n.wipeKeptTraces),
              _Bullet(l10n.wipeKeptSystemFiles),
              _Bullet(l10n.wipeKeptPowerLoss),
              _Heading(l10n.wipeExportTitle),
              Text(
                widget.onExport != null
                    ? l10n.wipeExportBody
                    : l10n.wipeExportUnavailable,
              ),
              if (widget.onExport != null) ...[
                const SizedBox(height: 12),
                OutlinedButton(
                  onPressed: _export,
                  child: Text(l10n.wipeExportAction),
                ),
              ],
              _Heading(l10n.wipeConfirmTitle),
              if (_held)
                ..._typedStep(l10n)
              else ...[
                Text(l10n.wipeHoldBody),
                const SizedBox(height: 12),
                _HoldButton(
                  label: l10n.wipeHoldAction,
                  hint: l10n.wipeHoldHint,
                  onHeld: () => setState(() => _held = true),
                  onTapped: () => setState(() => _tappedOnly = true),
                ),
                if (_tappedOnly) ...[
                  const SizedBox(height: 8),
                  Text(l10n.wipeHoldReminder),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _typedStep(AppLocalizations l10n) {
    final word = l10n.wipeConfirmationWord;
    return [
      Text(l10n.wipeTypeBody(word)),
      const SizedBox(height: 8),
      Text(l10n.wipeTypeHelper),
      const SizedBox(height: 16),
      // The help is a text like the others, not the small one of the
      // decoration. As the field takes the focus at once, a screen reader
      // starts there, so the field says it too.
      Semantics(
        hint: l10n.wipeTypeHelper,
        child: TextField(
          controller: _word,
          autofocus: true,
          // The keyboard must not change or complete what is typed: the word is
          // compared as it is (ADR 0043).
          autocorrect: false,
          enableSuggestions: false,
          smartDashesType: SmartDashesType.disabled,
          smartQuotesType: SmartQuotesType.disabled,
          textCapitalization: TextCapitalization.characters,
          decoration: InputDecoration(
            border: const OutlineInputBorder(),
            labelText: l10n.wipeTypeLabel(word),
          ),
        ),
      ),
      const SizedBox(height: 16),
      ValueListenableBuilder(
        valueListenable: _word,
        builder: (context, value, _) {
          final colors = Theme.of(context).colorScheme;
          return FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: colors.error,
              foregroundColor: colors.onError,
            ),
            onPressed: wipeConfirmationMatches(value.text, word) ? _wipe : null,
            icon: const Icon(Icons.delete_forever_outlined),
            label: Text(l10n.wipeAction),
          );
        },
      ),
    ];
  }
}

/// A button that a finger must hold. A tap only says so ([onTapped]).
///
/// Whoever cannot hold it activates it once instead: a screen reader, switch
/// access or voice control (they act on the semantics node, never on the
/// button) and a keyboard. The typed word still follows, so the wipe always
/// takes two deliberate steps (ADR 0043, "The screen").
class _HoldButton extends StatelessWidget {
  const new({
    required this.label,
    required this.hint,
    required this.onHeld,
    required this.onTapped,
  });

  final String label;
  final String hint;
  final VoidCallback onHeld;
  final VoidCallback onTapped;

  @override
  Widget build(BuildContext context) => CallbackShortcuts(
    bindings: {
      for (final key in [
        LogicalKeyboardKey.enter,
        LogicalKeyboardKey.numpadEnter,
        LogicalKeyboardKey.space,
        LogicalKeyboardKey.select,
      ])
        SingleActivator(key, includeRepeats: false): onHeld,
    },
    child: Semantics(
      container: true,
      button: true,
      enabled: true,
      label: label,
      hint: hint,
      onTap: onHeld,
      onLongPress: onHeld,
      excludeSemantics: true,
      child: FilledButton.icon(
        onPressed: onTapped,
        onLongPress: onHeld,
        icon: const Icon(Icons.touch_app_outlined),
        label: Text(label),
      ),
    ),
  );
}

class _Heading extends StatelessWidget {
  const new(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 24, bottom: 8),
    child: Semantics(
      header: true,
      child: Text(text, style: Theme.of(context).textTheme.titleMedium),
    ),
  );
}

class _Bullet extends StatelessWidget {
  const new(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const ExcludeSemantics(child: Text('•')),
        const SizedBox(width: 12),
        Expanded(child: Text(text)),
      ],
    ),
  );
}
