// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/domain/substance_colors.dart';
import 'package:zadrya/core/widgets/substance_dot.dart';
import 'package:zadrya/features/journal/application/journal_providers.dart';
import 'package:zadrya/features/journal/domain/models/timed_note.dart';
import 'package:zadrya/features/journal/presentation/calendar_labels.dart';
import 'package:zadrya/features/substances/application/substance_catalog.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

/// The color of a substance by name, which opens the palette
/// (docs/adr/0066-substance-colors.md).
class SubstanceColorTile extends ConsumerWidget {
  /// Creates the tile of [substanceRef]. [picked] is a color that is not
  /// stored yet. With [onPicked] the caller keeps the user's choice, and
  /// without it the tile stores it.
  const new({
    required this.substanceRef,
    this.picked,
    this.onPicked,
    super.key,
  });

  /// The substance.
  final String substanceRef;

  /// The color picked and not stored yet.
  final SubstanceColor? picked;

  /// Called with the color picked, instead of storing it.
  final ValueChanged<SubstanceColor>? onPicked;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final colors = ref.watch(substanceColorsProvider).value;
    final argb = picked?.argb ?? colors?[substanceRef];
    final color = argb == null ? null : SubstanceColor.of(argb);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      minTileHeight: 48,
      leading: SubstanceDot(argb ?? _next(ref, colors), size: 24),
      title: Text(l10n.substanceColorTitle),
      subtitle: Text(
        color != null
            ? l10n.substanceColorName(color.name)
            : argb != null
            ? l10n.substanceColorFromFile
            : l10n.substanceColorNone,
      ),
      trailing: const Icon(Icons.palette_outlined),
      onTap: () => unawaited(_pick(context, ref, color)),
    );
  }

  /// The color that Zadrya would choose now, null while that is not known.
  int? _next(WidgetRef ref, Map<String, int>? colors) {
    final catalog = ref.watch(substanceCatalogProvider).value;
    if (catalog == null || colors == null) return null;
    return SubstanceColor.leastUsed(
      catalog.familyOf(substanceRef),
      colors.values,
    ).argb;
  }

  Future<void> _pick(
    BuildContext context,
    WidgetRef ref,
    SubstanceColor? current,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final failed = AppLocalizations.of(context).experienceSaveFailed;
    final argb = await _showPalette(context, _Palette(current: current?.argb));
    final color = argb == null ? null : SubstanceColor.of(argb);
    if (color == null || !context.mounted) return;
    if (onPicked case final onPicked?) return onPicked(color);
    final repository = ref.read(ingestionRepositoryProvider);
    try {
      // Also when it is the one shown: from now on the user chose it.
      await repository.setSubstanceColor(substanceRef, color.argb);
    } on JournalException {
      messenger.showSnackBar(SnackBar(content: Text(failed)));
    }
  }
}

/// The color of the marker of a timed note, by name, which opens the palette
/// (docs/adr/0034-experience-screen.md).
class NoteColorTile extends StatelessWidget {
  /// Creates the tile of the stored color [argb].
  const new({required this.argb, required this.onPicked, super.key});

  /// The color, [TimedNote.noColorArgb] for none.
  final int argb;

  /// Called with the color picked, [TimedNote.noColorArgb] for none.
  final ValueChanged<int> onPicked;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final none = argb == TimedNote.noColorArgb;
    final color = SubstanceColor.of(argb);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      minTileHeight: 48,
      leading: SubstanceDot(none ? null : argb, size: 24),
      title: Text(l10n.substanceColorTitle),
      subtitle: Text(
        none
            ? l10n.noteColorNone
            : color != null
            ? l10n.substanceColorName(color.name)
            : l10n.substanceColorFromFile,
      ),
      trailing: const Icon(Icons.palette_outlined),
      onTap: () async {
        final picked = await _showPalette(
          context,
          _Palette(current: argb, isForNote: true),
        );
        if (picked != null && context.mounted) onPicked(picked);
      },
    );
  }
}

Future<int?> _showPalette(BuildContext context, _Palette palette) =>
    showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => palette,
    );

/// The palette by family. It closes with the color picked, as it is stored.
///
/// For a note it offers no color too, and names no family: there the hues do
/// not stand for a class.
class _Palette extends StatelessWidget {
  const new({required this.current, this.isForNote = false});

  final int? current;
  final bool isForNote;

  Widget _chip(BuildContext context, int? argb, String label) {
    final value = argb ?? TimedNote.noColorArgb;
    final selected = value == current;
    final dot = SubstanceDot(argb, size: 24);
    return ChoiceChip(
      avatar: selected ? null : dot,
      label: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (selected) ...[dot, const SizedBox(width: 8)],
          Flexible(child: Text(label)),
        ],
      ),
      selected: selected,
      onSelected: (_) => Navigator.pop(context, value),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      children: [
        Semantics(
          header: true,
          child: Text(l10n.substanceColorPick, style: text.titleLarge),
        ),
        const SizedBox(height: 4),
        if (isForNote)
          Wrap(children: [_chip(context, null, l10n.noteColorNone)])
        else
          Text(l10n.substanceColorPickAbout),
        for (final family in SubstanceFamily.values) ...[
          if (!isForNote)
            Padding(
              padding: const EdgeInsets.only(top: 16, bottom: 4),
              child: Semantics(
                header: true,
                child: Text(
                  substanceFamilyName(l10n, family),
                  style: text.titleSmall,
                ),
              ),
            ),
          Wrap(
            spacing: 8,
            children: [
              for (final color in family.colors)
                _chip(context, color.argb, l10n.substanceColorName(color.name)),
            ],
          ),
        ],
      ],
    );
  }
}
