// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/features/guides/application/guide_providers.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

/// The root screen of the Guides tab: the harm reduction notice and the
/// guides of the app language, in the order of the file
/// (docs/adr/0028-guides.md).
class GuidesScreen extends ConsumerWidget {
  /// Creates the screen; [onOpen] opens the guide with the given id.
  const new({required this.onOpen, super.key});

  /// Opens the guide with the given id.
  final void Function(String id) onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final language = Localizations.localeOf(context).languageCode;
    final catalog = ref.watch(guideCatalogProvider(language));
    return Scaffold(
      appBar: AppBar(
        title: Semantics(header: true, child: Text(l10n.guidesTab)),
      ),
      body: SafeArea(
        child: switch (catalog) {
          AsyncData(:final value) => _GuideList(catalog: value, onOpen: onOpen),
          AsyncError() => GuideMessage(text: l10n.guidesLoadError),
          _ => Center(
            child: CircularProgressIndicator(
              semanticsLabel: l10n.guidesLoading,
            ),
          ),
        },
      ),
    );
  }
}

class _GuideList extends StatelessWidget {
  const new({required this.catalog, required this.onOpen});

  final GuideCatalog catalog;
  final void Function(String id) onOpen;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          margin: EdgeInsets.zero,
          color: scheme.surfaceContainerHigh,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.health_and_safety_outlined, color: scheme.onSurface),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Semantics(
                        header: true,
                        child: Text(
                          l10n.harmReductionNoticeTitle,
                          style: theme.textTheme.titleMedium!.copyWith(
                            color: scheme.onSurface,
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        l10n.harmReductionNoticeBody,
                        style: theme.textTheme.bodyMedium!.copyWith(
                          color: scheme.onSurface,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        for (final guide in catalog.guides)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Card(
              margin: EdgeInsets.zero,
              color: scheme.surfaceContainer,
              clipBehavior: Clip.antiAlias,
              child: Semantics(
                onTapHint: l10n.guideOpenHint,
                child: ListTile(
                  minTileHeight: 64,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  title: Text(
                    guide.title,
                    style: theme.textTheme.titleMedium!.copyWith(
                      color: scheme.onSurface,
                    ),
                  ),
                  subtitle: Text(
                    guide.summary,
                    style: theme.textTheme.bodyMedium!.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  trailing: ExcludeSemantics(
                    child: Icon(Icons.chevron_right, color: scheme.onSurface),
                  ),
                  onTap: () => onOpen(guide.id),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// A short message in place of content that cannot be shown.
class GuideMessage extends StatelessWidget {
  /// Creates the message with the localized [text].
  const new({required this.text, super.key});

  /// The localized message.
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.error_outline, color: theme.colorScheme.error),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                text,
                style: theme.textTheme.bodyLarge!.copyWith(
                  color: theme.colorScheme.onSurface,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
