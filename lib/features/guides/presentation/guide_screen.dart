// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/features/guides/application/guide_providers.dart';
import 'package:zadrya/features/guides/presentation/guides_screen.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

/// One guide in the app language: its title, its blocks in order, then its
/// sources and licenses (docs/adr/0028-guides.md).
///
/// Links are never opened by the app: each one shows its address, which the
/// user can select or copy, and opens in a browser by their own action.
class GuideScreen extends ConsumerWidget {
  /// Creates the screen of the guide [guideId].
  const new({required this.guideId, super.key});

  /// The id of the guide, the same in every language.
  final String guideId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final language = Localizations.localeOf(context).languageCode;
    final catalog = ref.watch(guideCatalogProvider(language));
    return Scaffold(
      appBar: AppBar(),
      body: SafeArea(
        child: switch (catalog) {
          AsyncData(:final value) => switch (value.guide(guideId)) {
            final guide? => _GuideBody(guide: guide),
            null => GuideMessage(text: l10n.guideNotFound),
          },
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

class _GuideBody extends StatelessWidget {
  const new({required this.guide});

  final Guide guide;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final body = theme.textTheme.bodyLarge!.copyWith(color: scheme.onSurface);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
      children: [
        Semantics(
          header: true,
          child: Text(
            guide.title,
            style: theme.textTheme.headlineSmall!.copyWith(
              color: scheme.onSurface,
            ),
          ),
        ),
        const SizedBox(height: 16),
        for (final block in guide.blocks)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: switch (block) {
              GuideHeading(:final text) => Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Semantics(
                  header: true,
                  child: Text(
                    text,
                    style: theme.textTheme.titleLarge!.copyWith(
                      color: scheme.onSurface,
                    ),
                  ),
                ),
              ),
              GuideParagraph(:final text) => Text(text, style: body),
              GuideBullets(:final items) => _ItemList(
                markers: [for (final _ in items) '•'],
                items: items,
              ),
              GuideSteps(:final items) => _ItemList(
                markers: [for (var i = 1; i <= items.length; i++) '$i.'],
                items: items,
              ),
              GuideLink(:final label, :final url) => GuideAddress(
                label: label,
                url: url,
              ),
            },
          ),
        const SizedBox(height: 12),
        const Divider(),
        const SizedBox(height: 12),
        Semantics(
          header: true,
          child: Text(
            l10n.guideSourcesTitle,
            style: theme.textTheme.titleMedium!.copyWith(
              color: scheme.onSurface,
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          l10n.guideSourcesNote,
          style: theme.textTheme.bodyMedium!.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          l10n.guideLinksNote,
          style: theme.textTheme.bodyMedium!.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 12),
        for (final source in guide.sources)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: GuideAddress(
              label: source.name,
              detail: l10n.guideSourceLicense(source.license),
              url: source.url,
            ),
          ),
      ],
    );
  }
}

/// A bullet list or numbered steps: each item after its marker. The marker
/// is read by screen readers only for steps, where the order matters.
class _ItemList extends StatelessWidget {
  const new({required this.markers, required this.items});

  final List<String> markers;
  final List<String> items;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = theme.textTheme.bodyLarge!.copyWith(
      color: theme.colorScheme.onSurface,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (index, item) in items.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: MergeSemantics(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ConstrainedBox(
                    constraints: const BoxConstraints(minWidth: 28),
                    child: markers[index] == '•'
                        ? ExcludeSemantics(
                            child: Text(markers[index], style: style),
                          )
                        : Text(markers[index], style: style),
                  ),
                  Expanded(child: Text(item, style: style)),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// A labeled address outside the app, shown in full and selectable, with a
/// button that copies it. Nothing opens it from the app.
class GuideAddress extends StatelessWidget {
  /// Creates the address [url] with its [label] and an optional [detail].
  const new({required this.label, required this.url, this.detail, super.key});

  /// What the page is.
  final String label;

  /// A second line, such as the license of a source.
  final String? detail;

  /// The address.
  final Uri url;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final address = url.toString();
    return Card(
      margin: EdgeInsets.zero,
      color: scheme.surfaceContainer,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: ExcludeSemantics(
                child: Icon(Icons.link, color: scheme.onSurfaceVariant),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: theme.textTheme.titleSmall!.copyWith(
                        color: scheme.onSurface,
                      ),
                    ),
                    if (detail case final detail?)
                      Text(
                        detail,
                        style: theme.textTheme.bodySmall!.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    const SizedBox(height: 2),
                    SelectableText(
                      address,
                      style: theme.textTheme.bodyMedium!.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            IconButton(
              icon: const Icon(Icons.copy),
              tooltip: l10n.guideCopyAddress(label),
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: address));
                if (!context.mounted) return;
                ScaffoldMessenger.of(context)
                  ..hideCurrentSnackBar()
                  ..showSnackBar(
                    SnackBar(content: Text(l10n.guideAddressCopied)),
                  );
              },
            ),
          ],
        ),
      ),
    );
  }
}
