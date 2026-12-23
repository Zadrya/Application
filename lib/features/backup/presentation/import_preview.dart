// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/theme/figure_styles.dart';
import 'package:zadrya/core/widgets/wrapping_button.dart';
import 'package:zadrya/features/backup/application/import_flow.dart';
import 'package:zadrya/features/backup/domain/import_plan.dart';
import 'package:zadrya/features/backup/domain/pwj/pwj_mapping.dart';
import 'package:zadrya/features/backup/presentation/backup_widgets.dart';
import 'package:zadrya/features/backup/presentation/import_labels.dart';
import 'package:zadrya/features/backup/presentation/import_questions.dart';
import 'package:zadrya/features/onboarding/presentation/typed_confirmation.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

/// What an import would do, the questions it asks and its confirmation
/// (docs/adr/0050-import-flow.md, "The screens").
///
/// Its answers and its typed word belong to one [preview]: give each preview a
/// key of its own, so that a new one starts without them.
class ImportPreviewView extends StatefulWidget {
  /// Creates the view.
  const new(
    this.preview, {
    required this.onChoose,
    required this.onAnswer,
    required this.onConfirm,
    required this.onExport,
    required this.onCancel,
    this.endsOnboarding = false,
    super.key,
  });

  /// The preview shown.
  final ImportFlowPreview preview;

  /// Asks for the preview of the other mode.
  final ValueChanged<ImportMode> onChoose;

  /// Answers every question with the ids of the doses that were taken.
  final ValueChanged<Set<String>> onAnswer;

  /// Writes the import.
  final VoidCallback onConfirm;

  /// Opens the export; only a replace offers it.
  final VoidCallback? onExport;

  /// Leaves the import.
  final VoidCallback onCancel;

  /// Whether it is the import of the first launch: only a merge, which says
  /// that settings are not imported (ADR 0051).
  final bool endsOnboarding;

  @override
  State<ImportPreviewView> createState() => _ImportPreviewViewState();
}

class _ImportPreviewViewState extends State<ImportPreviewView> {
  late final Set<String> _taken = {...widget.preview.taken};
  late final List<PlannedHereTaken> _questions =
      widget.preview.plan.plannedHereTakenInFile;

  final GlobalKey _answeredLine = GlobalKey();

  /// Whether this preview is the reply to answers, over the same journal. It
  /// then opens at its numbers, where the user was, and not at the questions
  /// again.
  late final bool _opensAtNumbers =
      widget.preview.answered &&
      _questions.isNotEmpty &&
      !widget.preview.journalChanged;

  @override
  void initState() {
    super.initState();
    if (_opensAtNumbers) _showNumbers();
  }

  /// Scrolls to the line above the numbers after this frame. The questions
  /// before it are laid out as they are scrolled past, so where it is becomes
  /// known only step by step.
  void _showNumbers([int tries = 20]) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final line = _answeredLine.currentContext;
      if (line == null || !line.mounted) return;
      final position = Scrollable.of(line).position;
      final before = position.pixels;
      Scrollable.ensureVisible(line);
      if (position.pixels != before && tries > 0) _showNumbers(tries - 1);
    });
  }

  /// Whether the numbers shown include the boxes as they are.
  bool get _isAnswered =>
      widget.preview.canConfirm && setEquals(_taken, widget.preview.taken);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final ImportFlowPreview(:plan, :journalChanged) = widget.preview;
    // A PsychonautWiki Journal file has no zones, and says so.
    final fileHasZones =
        !plan.fileIssues.containsKey(PwjIssueKind.zoneAssumed) &&
        !plan.fileIssues.containsKey(PwjIssueKind.zoneUnknown);
    return CustomScrollView(
      slivers: [
        _box(top: 16, [
          if (journalChanged) ...[
            Semantics(
              container: true,
              liveRegion: true,
              child: NoticeLine(
                icon: Icons.update,
                text: l10n.importJournalChanged,
              ),
            ),
            const SizedBox(height: 16),
          ] else ...[
            Semantics(
              container: true,
              liveRegion: !_opensAtNumbers,
              child: Text(l10n.importPreviewNote),
            ),
            const SizedBox(height: 16),
          ],
          if (!widget.endsOnboarding) ...[
            ImportHeading(l10n.importModeTitle),
            _ModeChoice(mode: plan.mode, onChoose: widget.onChoose),
          ],
          if (_questions.isNotEmpty) ...[
            const SizedBox(height: 16),
            ImportHeading(l10n.importQuestionsTitle),
            Text(l10n.importQuestionsBody),
            const SizedBox(height: 12),
          ],
        ]),
        // Built as they are scrolled to: a file can have many.
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          sliver: SliverList.builder(
            itemCount: _questions.length,
            itemBuilder: (context, i) {
              final question = _questions[i];
              return ImportQuestionCard(
                question: question,
                fileHasZones: fileHasZones,
                taken: _taken.contains(question.id),
                onChanged: (taken) => setState(
                  () => taken
                      ? _taken.add(question.id)
                      : _taken.remove(question.id),
                ),
              );
            },
          ),
        ),
        _box(bottom: 16, [
          if (_questions.isNotEmpty)
            if (_isAnswered)
              Semantics(
                key: _answeredLine,
                container: true,
                liveRegion: _opensAtNumbers,
                child: Text(l10n.importQuestionsAnswered),
              )
            else ...[
              Text(l10n.importQuestionsNone),
              const SizedBox(height: 12),
              WrappingButton(
                l10n.importQuestionsContinue,
                onPressed: () => widget.onAnswer({..._taken}),
              ),
            ],
          const SizedBox(height: 24),
          _Counts(
            mode: plan.mode,
            counts: plan.counts,
            notices: _notices,
            fileIssues: plan.fileIssues,
            // Said in full below.
            leavesSettings: plan.leavesSettings && !widget.endsOnboarding,
            dates: importDatesText(
              l10n,
              Localizations.localeOf(context).toLanguageTag(),
              plan.firstAt,
              plan.lastAt,
            ),
            done: false,
          ),
          if (_isAnswered) ..._confirmation(l10n, plan),
          const SizedBox(height: 12),
          WrappingButton.outlined(
            MaterialLocalizations.of(context).cancelButtonLabel,
            onPressed: widget.onCancel,
          ),
        ]),
      ],
    );
  }

  /// The notices. Doses that are still asked about are not said to stay
  /// planned; a similar one has no notice (ADR 0041, Similar doses).
  Map<ImportNotice, int> get _notices {
    final notices = widget.preview.plan.notices;
    if (widget.preview.canConfirm) return notices;
    const planned = ImportNotice.plannedHereTakenInFile;
    final asked = _questions.where((question) => question.isSameRecord).length;
    return {...notices, planned: (notices[planned] ?? 0) - asked};
  }

  List<Widget> _confirmation(AppLocalizations l10n, ImportPlan plan) {
    if (plan.mode == ImportMode.merge) {
      return [
        const SizedBox(height: 24),
        if (widget.endsOnboarding) ...[
          OnboardingImportSettings(hidesNames: plan.fileHidesNames),
          const SizedBox(height: 24),
        ],
        WrappingButton(l10n.importConfirmMerge, onPressed: widget.onConfirm),
      ];
    }
    final unreadable = plan.counts.values.fold(0, (n, c) => n + c.unreadable);
    return [
      const SizedBox(height: 24),
      ImportHeading(l10n.importReplaceTitle),
      Text(l10n.importReplaceBody),
      const SizedBox(height: 8),
      Text(
        plan.settings != null
            ? l10n.importReplaceSettings
            : plan.reminderDeletes.isEmpty
            ? l10n.importReplaceKeeps
            : l10n.importReplaceKeepsOthers,
      ),
      if (plan.reminderDeletes.isNotEmpty) ...[
        const SizedBox(height: 8),
        Text(l10n.importReplaceAlerts(plan.reminderDeletes.length)),
      ],
      const SizedBox(height: 16),
      // An export refuses a journal it cannot read whole (ADR 0040).
      if (!plan.canExportFirst)
        NoticeLine(
          icon: Icons.warning_amber_outlined,
          text: unreadable > 0
              ? l10n.importReplaceUnreadable(unreadable)
              : l10n.importReplaceNoExport,
        )
      else ...[
        Text(l10n.importReplaceExport),
        const SizedBox(height: 12),
        WrappingButton.outlined(
          l10n.wipeExportAction,
          onPressed: widget.onExport,
        ),
      ],
      const SizedBox(height: 24),
      TypedConfirmation(
        word: l10n.importReplaceWord,
        body: l10n.importReplaceType(l10n.importReplaceWord),
        action: l10n.importReplaceAction,
        icon: Icons.swap_horiz,
        onConfirmed: widget.onConfirm,
      ),
    ];
  }

  static Widget _box(
    List<Widget> children, {
    double top = 0,
    double bottom = 0,
  }) => SliverPadding(
    padding: EdgeInsets.fromLTRB(16, top, 16, bottom),
    sliver: SliverToBoxAdapter(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    ),
  );
}

/// The summary of an import that was written.
class ImportSummaryView extends StatelessWidget {
  /// Creates the view.
  const new(
    this.summary, {
    required this.onClose,
    required this.onPickAnother,
    this.endsOnboarding = false,
    super.key,
  });

  /// What was written.
  final ImportSummary summary;

  /// Closes the import.
  final VoidCallback onClose;

  /// Starts another one, if the summary offers it.
  final VoidCallback? onPickAnother;

  /// Whether it was the import of the first launch, whose summary says again
  /// that settings were not imported (ADR 0051).
  final bool endsOnboarding;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            container: true,
            liveRegion: true,
            child: NoticeLine(
              icon: Icons.check_circle_outline,
              text: summary.mode == ImportMode.merge
                  ? l10n.importDoneMerge
                  : l10n.importDoneReplace,
            ),
          ),
          const SizedBox(height: 24),
          _Counts(
            mode: summary.mode,
            counts: summary.counts,
            notices: summary.notices,
            fileIssues: summary.fileIssues,
            done: true,
          ),
          const SizedBox(height: 24),
          if (endsOnboarding) ...[
            OnboardingImportSettings(hidesNames: summary.fileHidesNames),
            const SizedBox(height: 24),
          ],
          WrappingButton(l10n.importDoneAction, onPressed: onClose),
          if (onPickAnother case final onPickAnother?) ...[
            const SizedBox(height: 12),
            WrappingButton.outlined(
              l10n.importPickAnother,
              onPressed: onPickAnother,
            ),
          ],
        ],
      ),
    );
  }
}

/// Says which settings the import of the first launch brings: only that
/// substance names are hidden, when the file has them hidden (ADR 0051,
/// "Settings stay the device's, but for hidden names").
class OnboardingImportSettings extends StatelessWidget {
  /// Creates the notice.
  const new({required this.hidesNames, super.key});

  /// Whether the file has substance names hidden.
  final bool hidesNames;

  @override
  Widget build(BuildContext context) => NoticeLine(
    icon: Icons.settings_outlined,
    text: hidesNames
        ? AppLocalizations.of(context).onboardingImportNamesHidden
        : AppLocalizations.of(context).onboardingImportSettings,
  );
}

/// A heading of the import.
class ImportHeading extends StatelessWidget {
  /// Creates the heading.
  const new(this.text, {super.key});

  /// The heading.
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Semantics(
      header: true,
      child: Text(text, style: Theme.of(context).textTheme.titleMedium),
    ),
  );
}

class _ModeChoice extends StatelessWidget {
  const new({required this.mode, required this.onChoose});

  final ImportMode mode;
  final ValueChanged<ImportMode> onChoose;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return RadioGroup<ImportMode>(
      groupValue: mode,
      onChanged: (chosen) {
        if (chosen != null && chosen != mode) onChoose(chosen);
      },
      child: Column(
        children: [
          for (final (value, title, body) in [
            (ImportMode.merge, l10n.importModeMerge, l10n.importModeMergeBody),
            (
              ImportMode.replace,
              l10n.importModeReplace,
              l10n.importModeReplaceBody,
            ),
          ])
            RadioListTile<ImportMode>(
              contentPadding: EdgeInsets.zero,
              value: value,
              title: Text(title),
              subtitle: Text(body),
            ),
        ],
      ),
    );
  }
}

/// The counts per kind of record, then the notices and what reading the file
/// changed: counts too, never a row for each (ADR 0041, The preview).
class _Counts extends StatelessWidget {
  const new({
    required this.mode,
    required this.counts,
    required this.notices,
    required this.fileIssues,
    required this.done,
    this.dates,
    this.leavesSettings = false,
  });

  final ImportMode mode;
  final Map<ImportRecordKind, ImportCounts> counts;
  final Map<ImportNotice, int> notices;
  final Map<PwjIssueKind, int> fileIssues;
  final String? dates;

  /// Whether the file has settings that stay out.
  final bool leavesSettings;

  /// Whether it was written, or only would be.
  final bool done;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final isEmpty = counts.values.every((count) => count.inFile == 0);
    // The zones first: they change how every time is read (ADR 0026).
    const zones = [PwjIssueKind.zoneUnknown, PwjIssueKind.zoneAssumed];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ImportHeading(
          done ? l10n.importCountsDoneTitle : l10n.importCountsTitle,
        ),
        if (dates case final dates?) Text(dates),
        if (isEmpty)
          NoticeLine(
            icon: Icons.info_outline,
            text: mode == ImportMode.replace && !done
                ? l10n.importEmptyReplace
                : l10n.importEmpty,
          ),
        for (final MapEntry(key: kind, value: count) in counts.entries)
          if (importCountLines(l10n, count, done: done) case final lines
              when lines.isNotEmpty)
            MergeSemantics(
              child: Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      importKindLabel(l10n, kind),
                      style: theme.textTheme.titleSmall,
                    ),
                    for (final line in lines)
                      Text(line, style: FigureStyles.of(context).time),
                  ],
                ),
              ),
            ),
        if ((counts[ImportRecordKind.reminder]?.inserted ?? 0) > 0)
          _line(Icons.info_outline, l10n.importRemindersOff),
        if (leavesSettings) _line(Icons.info_outline, l10n.importSettingsLeft),
        for (final MapEntry(key: notice, value: count) in notices.entries)
          if (count > 0)
            _line(Icons.info_outline, importNoticeText(l10n, notice, count)),
        if (fileIssues.isNotEmpty) ...[
          const SizedBox(height: 24),
          ImportHeading(l10n.importIssuesTitle),
          for (final kind in [
            ...zones,
            ...PwjIssueKind.values.where((kind) => !zones.contains(kind)),
          ])
            if (fileIssues[kind] case final count?)
              _line(
                kind == PwjIssueKind.zoneUnknown
                    ? Icons.warning_amber_outlined
                    : Icons.info_outline,
                importIssueText(l10n, kind, count),
              ),
        ],
      ],
    );
  }

  static Widget _line(IconData icon, String text) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: NoticeLine(icon: icon, text: text),
  );
}
