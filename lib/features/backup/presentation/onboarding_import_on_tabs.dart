// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/features/backup/application/import_flow.dart';
import 'package:zadrya/features/backup/presentation/import_preview.dart';
import 'package:zadrya/features/onboarding/presentation/tell_on_tabs.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

/// Shows the summary of the import that ended the first launch over the tabs,
/// [child], once (docs/adr/0051-onboarding-import.md, "The screens").
class OnboardingImportOnTabs extends ConsumerStatefulWidget {
  /// Creates the widget around [child].
  const new({required this.child, super.key});

  /// What it wraps: the tabs.
  final Widget child;

  @override
  ConsumerState<OnboardingImportOnTabs> createState() => _OnTabsState();
}

class _OnTabsState extends ConsumerState<OnboardingImportOnTabs>
    with TellOnTabs<OnboardingImportOnTabs> {
  @override
  Future<void> tell() async {
    final summary = ref.read(lastOnboardingImportProvider);
    if (summary == null) return;
    ref.read(lastOnboardingImportProvider.notifier).dismiss();
    // A page and not a dialog: the counts are long at large text sizes.
    await Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => OnboardingImportSummaryScreen(summary),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// The summary of the import that ended the first launch.
class OnboardingImportSummaryScreen extends StatelessWidget {
  /// Creates the screen of [summary].
  const new(this.summary, {super.key});

  /// What was written.
  final ImportSummary summary;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Semantics(
        header: true,
        child: Text(AppLocalizations.of(context).settingsImport),
      ),
    ),
    body: SafeArea(
      child: ImportSummaryView(
        summary,
        onClose: () => Navigator.of(context).pop(),
        onPickAnother: null,
        endsOnboarding: true,
      ),
    ),
  );
}
