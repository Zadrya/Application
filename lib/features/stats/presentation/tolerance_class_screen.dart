// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/features/stats/application/stats_providers.dart';
import 'package:zadrya/features/stats/presentation/stats_widgets.dart';
import 'package:zadrya/features/stats/presentation/tolerance_section.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

/// The estimated tolerance of one cross-tolerance class for one consumer:
/// every member's doses, each with its own recovery times (UC-08;
/// docs/adr/0020-tolerance-model.md, "Cross-tolerance").
class ToleranceClassScreen extends StatelessWidget {
  /// Creates the screen of the class [groupId] for [consumer] (null is the
  /// user).
  const new({required this.groupId, this.consumer, super.key});

  /// The cross-tolerance group's id in the dataset.
  final String groupId;

  /// The consumer, null for the user.
  final String? consumer;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Consumer(
          builder: (context, ref, _) {
            final sources = ref.watch(statsSourcesProvider).value;
            final name = sources == null
                ? groupId
                : crossToleranceClassName(sources, groupId) ?? groupId;
            return Semantics(
              header: true,
              child: Text(l10n.statsToleranceClassTitle(name)),
            );
          },
        ),
      ),
      body: SafeArea(
        child: StatsLoader(
          builder: (context, sources) {
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (consumer case final name?)
                  StatsNotice(l10n.statsConsumerNamed(name)),
                if (sources.problemCount > 0)
                  StatsNotice(
                    l10n.statsReadProblems(sources.problemCount),
                    icon: Icons.warning_amber,
                  ),
                ...zoneNotices(context, sources),
                Consumer(
                  builder: (context, ref, _) {
                    final view = ref.watch(
                      statsToleranceViewProvider(
                        target: groupId,
                        isClass: true,
                        consumer: consumer,
                      ),
                    );
                    return view == null
                        ? const SizedBox.shrink()
                        : ToleranceSection(sources: sources, view: view);
                  },
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
