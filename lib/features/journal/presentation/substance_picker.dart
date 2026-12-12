// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:material_ui/material_ui.dart';
import 'package:zadrya/features/dataset/domain/models/substance_dataset.dart';
import 'package:zadrya/features/journal/domain/models/custom_substance.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

/// A substance the logging form can log: one of the catalog, or one the
/// user created.
@immutable
final class LogSubstance {
  /// A catalog substance.
  new catalog(Substance this.catalog)
    : ref = catalog.name,
      name = catalog.name,
      custom = null;

  /// A custom substance.
  new custom(CustomSubstance this.custom)
    : ref = custom.id,
      name = custom.name,
      catalog = null;

  /// A substance an ingestion refers to that is neither in the catalog nor
  /// among the user's (a substance the dataset renamed or removed): its
  /// reference is its name, and it has no data.
  const new unlisted(this.ref) : name = ref, catalog = null, custom = null;

  /// The substance_ref stored in the ingestion.
  final String ref;

  /// The name shown.
  final String name;

  /// The catalog entry, for a catalog substance.
  final Substance? catalog;

  /// The custom substance, for one the user created.
  final CustomSubstance? custom;

  @override
  bool operator ==(Object other) => other is LogSubstance && other.ref == ref;

  @override
  int get hashCode => ref.hashCode;
}

/// Picks the substance to log: recent ones, the user's own, then the
/// catalog, filtered by name or alias ignoring case
/// (docs/adr/0027-logging-an-ingestion.md, Substance picker).
class SubstancePickerScreen extends StatefulWidget {
  /// Creates the picker.
  const new({
    required this.catalog,
    required this.custom,
    required this.recent,
    super.key,
  });

  /// The catalog substances.
  final List<Substance> catalog;

  /// The user's custom substances.
  final List<CustomSubstance> custom;

  /// Recently logged substances, most recent first.
  final List<LogSubstance> recent;

  @override
  State<SubstancePickerScreen> createState() => _SubstancePickerScreenState();
}

class _SubstancePickerScreenState extends State<SubstancePickerScreen> {
  String _query = '';

  bool _matches(String name, [List<String> aliases = const []]) {
    final query = _query.trim().toLowerCase();
    if (query.isEmpty) return true;
    return name.toLowerCase().contains(query) ||
        aliases.any((alias) => alias.toLowerCase().contains(query));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final recent = [
      for (final s in widget.recent)
        if (_matches(s.name, s.catalog?.aliases ?? const [])) s,
    ];
    final custom = [
      for (final s in widget.custom)
        if (_matches(s.name)) LogSubstance.custom(s),
    ];
    final catalog = [
      for (final s in widget.catalog)
        if (_matches(s.name, s.aliases)) LogSubstance.catalog(s),
    ];
    final sections = [
      (l10n.logSubstanceRecent, recent),
      (l10n.logSubstanceCustom, custom),
      (l10n.logSubstanceCatalog, catalog),
    ];
    return Scaffold(
      appBar: AppBar(
        title: Semantics(header: true, child: Text(l10n.logSubstanceChoose)),
      ),
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              sliver: SliverToBoxAdapter(
                child: TextField(
                  autofocus: true,
                  decoration: InputDecoration(
                    labelText: l10n.logSubstanceSearch,
                    prefixIcon: const Icon(Icons.search),
                  ),
                  onChanged: (value) => setState(() => _query = value),
                ),
              ),
            ),
            if (recent.isEmpty && custom.isEmpty && catalog.isEmpty)
              SliverPadding(
                padding: const EdgeInsets.all(16),
                sliver: SliverToBoxAdapter(
                  child: Text(l10n.logSubstanceNoMatch),
                ),
              ),
            for (final (title, items) in sections)
              if (items.isNotEmpty) ...[
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                  sliver: SliverToBoxAdapter(
                    child: Semantics(
                      header: true,
                      child: Text(
                        title,
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                    ),
                  ),
                ),
                SliverList.builder(
                  itemCount: items.length,
                  itemBuilder: (context, index) {
                    final item = items[index];
                    return ListTile(
                      minTileHeight: 48,
                      title: Text(item.name),
                      onTap: () => Navigator.of(context).pop(item),
                    );
                  },
                ),
              ],
          ],
        ),
      ),
    );
  }
}
