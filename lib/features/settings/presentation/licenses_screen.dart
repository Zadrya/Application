// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/app_version.dart';
import 'package:zadrya/features/guides/presentation/guide_screen.dart';
import 'package:zadrya/features/settings/presentation/settings_widgets.dart';
import 'package:zadrya/features/substances/application/substance_catalog.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

/// Where the text of each license named by its SPDX identifier is.
const _licenseAddresses = {
  'CC-BY-4.0': 'https://creativecommons.org/licenses/by/4.0/',
  'CC-BY-SA-4.0': 'https://creativecommons.org/licenses/by-sa/4.0/',
  'GPL-3.0-or-later': 'https://www.gnu.org/licenses/gpl-3.0.html',
};

/// The app's own license and source code, the attributions of its data and
/// texts, and the way to every license text
/// (docs/adr/0068-licenses-and-attributions.md).
class LicensesScreen extends ConsumerWidget {
  /// Creates the screen.
  const new({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final dataset = ref.watch(substanceCatalogProvider).value?.dataset;
    return Scaffold(
      appBar: AppBar(
        title: Semantics(header: true, child: Text(l10n.settingsLicensesTitle)),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            SettingsSectionHeading(l10n.appTitle),
            _Body(l10n.licensesApp),
            _Address(
              label: l10n.licensesSourceCode,
              detail: l10n.licensesSourceCodeVersion(appVersion),
              url: 'https://github.com/Zadrya/Application',
            ),
            SettingsSectionHeading(l10n.settingsDatasetTitle),
            _Body(
              dataset == null
                  ? l10n.settingsDatasetAttribution
                  : l10n.licensesDataset('${dataset.datasetVersion}'),
            ),
            // Whoever shares the dataset must meet both.
            _Address(
              label: l10n.licensesDatasetLicense('CC BY-SA 4.0'),
              url: _licenseAddresses['CC-BY-SA-4.0']!,
            ),
            _Address(
              label: l10n.licensesDatasetLicense('GPL-3.0-or-later'),
              url: _licenseAddresses['GPL-3.0-or-later']!,
            ),
            if (dataset != null)
              for (final source in dataset.attribution)
                _Address(
                  label: source.name,
                  detail: switch (_licenseAddresses[source.license]) {
                    final address? => l10n.licensesSourceLicense(
                      source.license,
                      address,
                    ),
                    null => l10n.licensesSourceLicenseOnly(source.license),
                  },
                  url: source.url,
                ),
            SettingsSectionHeading(l10n.licensesTextsHeading),
            _Body(l10n.licensesTexts),
            _Address(
              label: 'PsychonautWiki Journal', // l10n-ignore: a name
              detail: l10n.licensesSourceLicense(
                'GPL-3.0-or-later',
                _licenseAddresses['GPL-3.0-or-later']!,
              ),
              url:
                  'https://github.com/isaakhanimann/'
                  'psychonautwiki-journal-android',
            ),
            SettingsSectionHeading(l10n.licensesComponentsHeading),
            _Body(l10n.licensesComponents),
            MergeSemantics(
              child: ListTile(
                leading: const Icon(Icons.description_outlined),
                title: Text(l10n.licensesAll),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => showLicensePage(
                  context: context,
                  applicationName: l10n.appTitle,
                  applicationVersion: appVersion,
                  applicationLegalese: l10n.licensesApp,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Body extends StatelessWidget {
  const new(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
    child: Text(text, style: Theme.of(context).textTheme.bodyMedium),
  );
}

class _Address extends StatelessWidget {
  const new({required this.label, required this.url, this.detail});

  final String label;
  final String? detail;
  final String url;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
    child: GuideAddress(label: label, detail: detail, url: Uri.parse(url)),
  );
}
