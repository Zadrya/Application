// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:material_ui/material_ui.dart';
import 'package:zadrya/features/onboarding/application/launch_controller.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

/// The typed confirmation of something that deletes the journal: the wipe
/// (UC-14; docs/adr/0043-wiping-all-data.md, "The screen") and the replace of
/// an import (UC-12; docs/adr/0050-import-flow.md). The button does nothing
/// until [word] is typed.
class TypedConfirmation extends StatefulWidget {
  /// Creates the confirmation.
  const new({
    required this.word,
    required this.body,
    required this.action,
    required this.icon,
    required this.onConfirmed,
    this.autofocus = false,
    super.key,
  });

  /// The localized word to type.
  final String word;

  /// What typing it does.
  final String body;

  /// The label of the button.
  final String action;

  /// The icon of the button.
  final IconData icon;

  /// Called when the button is pressed with the word typed.
  final VoidCallback onConfirmed;

  /// Whether the field takes the focus at once.
  final bool autofocus;

  @override
  State<TypedConfirmation> createState() => _TypedConfirmationState();
}

class _TypedConfirmationState extends State<TypedConfirmation> {
  final _word = TextEditingController();

  @override
  void dispose() {
    _word.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(widget.body),
        const SizedBox(height: 8),
        Text(l10n.wipeTypeHelper),
        const SizedBox(height: 16),
        // The help is a text like the others, not the small one of the
        // decoration. As the field can take the focus at once, a screen reader
        // starts there, so the field says it too.
        Semantics(
          hint: l10n.wipeTypeHelper,
          child: TextField(
            controller: _word,
            autofocus: widget.autofocus,
            // The keyboard must not change or complete what is typed: the word
            // is compared as it is (ADR 0043).
            autocorrect: false,
            enableSuggestions: false,
            smartDashesType: SmartDashesType.disabled,
            smartQuotesType: SmartQuotesType.disabled,
            textCapitalization: TextCapitalization.characters,
            decoration: InputDecoration(
              border: const OutlineInputBorder(),
              // Made smaller rather than cut: at 200 % text a long word would
              // lose the end that has to be typed.
              label: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(l10n.wipeTypeLabel(widget.word)),
              ),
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
              onPressed: wipeConfirmationMatches(value.text, widget.word)
                  ? widget.onConfirmed
                  : null,
              icon: Icon(widget.icon),
              label: Text(widget.action),
            );
          },
        ),
      ],
    );
  }
}
