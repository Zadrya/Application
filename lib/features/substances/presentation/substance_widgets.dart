// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/features/substances/application/substance_catalog.dart';
import 'package:zadrya/features/substances/domain/interactions/interaction_index.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

/// Builds [builder] once the catalog is loaded; shows progress while it
/// loads, and the reason when it cannot be read.
class CatalogLoader extends ConsumerWidget {
  /// Creates the loader.
  const new({required this.builder, super.key});

  /// The content, built from the loaded catalog.
  final Widget Function(BuildContext context, SubstanceCatalog catalog) builder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return switch (ref.watch(substanceCatalogProvider)) {
      AsyncData(:final value) => builder(context, value),
      AsyncError() => MessageBody(
        icon: Icons.error_outline,
        text: l10n.substancesLoadFailed,
      ),
      _ => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CircularProgressIndicator(),
              const SizedBox(height: 16),
              Text(l10n.substancesLoading, textAlign: TextAlign.center),
            ],
          ),
        ),
      ),
    };
  }
}

/// A message in the middle of an otherwise empty body, with an icon.
class MessageBody extends StatelessWidget {
  /// Creates the message.
  const new({required this.icon, required this.text, super.key});

  /// The icon above the text.
  final IconData icon;

  /// The localized text.
  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Icon(icon, color: colors.onSurfaceVariant, size: 40),
        const SizedBox(height: 16),
        Text(
          text,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyLarge,
        ),
      ],
    );
  }
}

/// A section heading, announced as a heading.
class SectionHeading extends StatelessWidget {
  /// Creates the heading.
  const new(this.text, {super.key});

  /// The localized heading.
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 24, bottom: 8),
      child: Semantics(
        header: true,
        child: Text(text, style: Theme.of(context).textTheme.titleLarge),
      ),
    );
  }
}

/// Secondary text: a note, an explanation or a "no data" message.
class NoteText extends StatelessWidget {
  /// Creates the note.
  const new(this.text, {super.key});

  /// The localized text.
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Text(
      text,
      style: theme.textTheme.bodyMedium!.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
      ),
    );
  }
}

/// How an interaction level is drawn: an icon and a label always go with
/// its colors, so color is never the only cue, and "no data" and "no known
/// interaction" never look like a clear result (no check mark, no green).
@immutable
final class LevelStyle {
  const new _({
    required this.icon,
    required this.background,
    required this.foreground,
  });

  /// The style of [level] in [colors].
  factory of(InteractionLevel level, ColorScheme colors) => switch (level) {
    InteractionLevel.dangerous => LevelStyle._(
      icon: Icons.dangerous_outlined,
      background: colors.errorContainer,
      foreground: colors.onErrorContainer,
    ),
    InteractionLevel.unsafe => LevelStyle._(
      icon: Icons.warning_amber,
      background: colors.primaryContainer,
      foreground: colors.onPrimaryContainer,
    ),
    InteractionLevel.uncertain => LevelStyle._(
      icon: Icons.help_outline,
      background: colors.secondaryContainer,
      foreground: colors.onSecondaryContainer,
    ),
    InteractionLevel.noData => LevelStyle._(
      icon: Icons.block,
      background: colors.surfaceContainerHighest,
      foreground: colors.onSurface,
    ),
    InteractionLevel.noneKnown => LevelStyle._(
      icon: Icons.info_outline,
      background: colors.surfaceContainerHighest,
      foreground: colors.onSurface,
    ),
  };

  /// The icon.
  final IconData icon;

  /// The fill.
  final Color background;

  /// Text and icon on [background].
  final Color foreground;
}

/// The level of a dataset severity.
InteractionLevel levelOfSeverity(InteractionSeverity severity) =>
    InteractionLevel.values.byName(severity.name);

/// A level's icon and localized label on its colors.
class LevelBadge extends StatelessWidget {
  /// Creates the badge.
  const new(this.level, {super.key});

  /// The level.
  final InteractionLevel level;

  @override
  Widget build(BuildContext context) {
    final style = LevelStyle.of(level, Theme.of(context).colorScheme);
    final text = Theme.of(context).textTheme.labelLarge!;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: style.background,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(style.icon, size: 18, color: style.foreground),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                AppLocalizations.of(context).interactionLevel(level.name),
                style: text.copyWith(color: style.foreground),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// [text] cut to [maxLines], with a button to show all of it, and to cut it
/// again, when it does not fit (a long list of group members, for
/// example). The button appears only when the text is cut.
class ExpandableText extends StatefulWidget {
  /// Creates the text.
  const new(this.text, {this.maxLines = 4, this.style, super.key});

  /// The text.
  final String text;

  /// The lines shown while it is cut.
  final int maxLines;

  /// The style; the ambient text style when null.
  final TextStyle? style;

  @override
  State<ExpandableText> createState() => _ExpandableTextState();
}

class _ExpandableTextState extends State<ExpandableText> {
  var _expanded = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final style = DefaultTextStyle.of(context).style.merge(widget.style);
    return LayoutBuilder(
      builder: (context, constraints) {
        final painter = TextPainter(
          text: TextSpan(text: widget.text, style: style),
          maxLines: widget.maxLines,
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
          locale: Localizations.maybeLocaleOf(context),
        )..layout(maxWidth: constraints.maxWidth);
        final cut = painter.didExceedMaxLines;
        painter.dispose();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.text,
              style: widget.style,
              maxLines: _expanded ? null : widget.maxLines,
              overflow: _expanded ? null : TextOverflow.ellipsis,
            ),
            if (cut)
              TextButton(
                onPressed: () => setState(() => _expanded = !_expanded),
                child: Text(_expanded ? l10n.textShowLess : l10n.textShowAll),
              ),
          ],
        );
      },
    );
  }
}
