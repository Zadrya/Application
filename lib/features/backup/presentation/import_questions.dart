// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:zadrya/core/theme/figure_styles.dart';
import 'package:zadrya/features/backup/domain/import_plan.dart';
import 'package:zadrya/features/backup/domain/import_texts.dart';
import 'package:zadrya/features/backup/presentation/backup_widgets.dart';
import 'package:zadrya/features/backup/presentation/import_labels.dart';
import 'package:zadrya/features/journal/application/journal_providers.dart';
import 'package:zadrya/features/journal/domain/consumer_names.dart';
import 'package:zadrya/features/journal/domain/models/custom_substance.dart';
import 'package:zadrya/features/journal/domain/models/custom_unit.dart';
import 'package:zadrya/features/journal/domain/models/ingestion.dart';
import 'package:zadrya/features/journal/presentation/calendar_labels.dart'
    show substanceName;
import 'package:zadrya/features/journal/presentation/experience_dialogs.dart'
    show formatInZone;
import 'package:zadrya/features/journal/presentation/experience_sections.dart'
    show doseText;
import 'package:zadrya/features/journal/presentation/log_labels.dart'
    show formatDose, routeLabel;
import 'package:zadrya/l10n/generated/app_localizations.dart';

/// One question about a dose planned on the device and taken in the file
/// (ADR 0041, Planned doses): which dose it is, whether the file has it only as
/// a similar dose of its own, every field in which the two versions differ, the
/// equal or similar dose already taken if there is one, and a box to say that
/// it was taken, or that it is the same dose.
class ImportQuestionCard extends ConsumerWidget {
  /// Creates the card.
  const new({
    required this.question,
    required this.fileHasZones,
    required this.taken,
    required this.onChanged,
    super.key,
  });

  /// The two versions.
  final PlannedHereTaken question;

  /// Whether the zones in the file are its own. Those of a PsychonautWiki
  /// Journal file are the device's, and a confirmed dose keeps the one it has.
  final bool fileHasZones;

  /// Whether the box is checked.
  final bool taken;

  /// Called with the new state of the box.
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final custom = ref.watch(customSubstancesProvider);
    final names = {
      if (!custom.hasError)
        for (final s in custom.value?.items ?? const <CustomSubstance>[])
          s.id: s.name,
    };
    final here = question.here;
    final name = substanceName(l10n, names, here.substanceRef);
    final differences = _differences(context, l10n);
    final additions = _additions(l10n);
    // A similar dose of the file is added when the box is left clear, so one
    // logged by hand counts twice either way.
    final alreadyTaken = question.isSameRecord
        ? l10n.importQuestionAlreadyTaken
        : l10n.importQuestionSimilarTaken;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(name, style: theme.textTheme.titleMedium),
            ),
            const SizedBox(height: 4),
            Text(
              l10n.importQuestionPlanned(
                _dose(l10n, here, question.unitHere),
                _time(context, l10n, here.startAt, here.zoneId),
              ),
              style: FigureStyles.of(context).time,
            ),
            if (!question.isSameRecord) ...[
              const SizedBox(height: 8),
              Text(l10n.importQuestionSimilar),
            ],
            if (differences.isEmpty && additions.isEmpty) ...[
              const SizedBox(height: 8),
              Text(l10n.importQuestionSame),
            ],
            for (final (label, mine, theirs) in differences)
              _Difference(label: label, here: mine, inFile: theirs),
            for (final line in additions) ...[
              const SizedBox(height: 8),
              Text(l10n.importNotesAlso(line)),
            ],
            if (question.takenHere case final same?) ...[
              const SizedBox(height: 12),
              NoticeLine(
                icon: Icons.warning_amber_outlined,
                text: alreadyTaken(
                  _dose(l10n, same, question.unitTakenHere),
                  _time(context, l10n, same.startAt, same.zoneId),
                ),
              ),
            ],
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              title: Text(
                question.isSameRecord
                    ? l10n.importQuestionTaken(name)
                    : l10n.importQuestionSameDose(name),
              ),
              value: taken,
              onChanged: (value) => onChanged(value ?? false),
            ),
          ],
        ),
      ),
    );
  }

  /// The lines confirming it writes into the notes besides those of the file,
  /// as `ImportWriter` does: none that the notes hold already.
  List<String> _additions(AppLocalizations l10n) {
    final PlannedHereTaken(:here, :inFile) = question;
    final notes = addToNotes(here.notes, [inFile.notes]);
    final wording = importWording(l10n);
    return [
      for (final addition in question.noteAdditions)
        if (wording.addition(addition) case final line
            when !holdsText(notes, line))
          line,
    ];
  }

  /// The name of each field that differs, as it is here and in the file.
  List<(String, String, String)> _differences(
    BuildContext context,
    AppLocalizations l10n,
  ) {
    final PlannedHereTaken(:here, :inFile, :unitHere, :unitInFile) = question;
    // Two moments in different minutes of a clock, or its seconds.
    final zoneInFile = fileHasZones ? inFile.zoneId : here.zoneId;
    (String, String) times(DateTime mine, DateTime theirs) {
      final short = (
        _time(context, l10n, mine, here.zoneId),
        _time(context, l10n, theirs, zoneInFile),
      );
      return short.$1 != short.$2
          ? short
          : (
              _time(context, l10n, mine, here.zoneId, seconds: true),
              _time(context, l10n, theirs, zoneInFile, seconds: true),
            );
    }

    String given(String? text) => text ?? l10n.importNotGiven;
    String kept(String? theirs, {required bool stays}) =>
        theirs ?? (stays ? l10n.importNotGivenKept : l10n.importNotGiven);

    final sameStart = here.startAt == inFile.startAt;
    final (start, startInFile) = times(here.startAt, inFile.startAt);
    final (end, endInFile) = switch ((here.endAt, inFile.endAt)) {
      (final mine?, final theirs?) => times(mine, theirs),
      (final mine, final theirs) => (
        given(mine == null ? null : times(mine, mine).$1),
        kept(
          theirs == null ? null : times(theirs, theirs).$2,
          stays: sameStart && mine != null,
        ),
      ),
    };
    String person(Ingestion dose) =>
        cleanConsumerName(dose.consumerName) ?? l10n.experienceConsumerMe;
    final addsNotes = !holdsText(here.notes, inFile.notes);
    return [
      if (!sameStart) (l10n.experienceTimeLabel, start, startInFile),
      if (here.endAt != inFile.endAt) (l10n.importFieldEnd, end, endInFile),
      if (_dose(l10n, here, unitHere) != _dose(l10n, inFile, unitInFile))
        (
          l10n.logDoseLabel,
          _dose(l10n, here, unitHere),
          _dose(l10n, inFile, unitInFile),
        ),
      if (here.route != inFile.route)
        (
          l10n.logRouteLabel,
          routeLabel(l10n, here.route),
          routeLabel(l10n, inFile.route),
        ),
      if (here.stomach != inFile.stomach)
        (
          l10n.importFieldStomach,
          given(_stomach(l10n, here.stomach)),
          kept(_stomach(l10n, inFile.stomach), stays: here.stomach != null),
        ),
      if (!sameConsumer(here.consumerName, inFile.consumerName))
        (l10n.logConsumerLabel, person(here), person(inFile)),
      if (here.zoneId != zoneInFile)
        (l10n.importFieldZone, here.zoneId, zoneInFile),
      if (addsNotes)
        (
          l10n.experienceNotesLabel,
          given(here.notes.trim().isEmpty ? null : here.notes.trim()),
          here.notes.trim().isEmpty
              ? inFile.notes.trim()
              : l10n.importNotesAdded(inFile.notes.trim()),
        ),
    ];
  }

  static String _dose(
    AppLocalizations l10n,
    Ingestion ingestion,
    CustomUnit? unit,
  ) {
    final text = doseText(l10n, ingestion, unit?.name);
    if (unit == null || ingestion.dose == null) return text;
    // What one unit holds can differ too, so the count alone says too little.
    final perUnit = unit.dosePerUnit;
    return l10n.importUnitMeaning(
      text,
      [
        if (perUnit == null)
          l10n.settingsUnitDoseUnknown(unit.unit)
        else
          l10n.settingsUnitDose(
            unit.unit,
            formatDose(l10n, perUnit),
            ingestion.units,
          ),
        if (unit.isEstimate) l10n.settingsUnitEstimated,
      ].join('. '),
    );
  }

  static String _time(
    BuildContext context,
    AppLocalizations l10n,
    DateTime at,
    String zoneId, {
    bool seconds = false,
  }) {
    // A zone this device does not know is said to be UTC, never guessed.
    final zone = tz.timeZoneDatabase.locations[zoneId] ?? tz.UTC;
    final text = seconds
        ? DateFormat.yMMMd(Localizations.localeOf(context).toLanguageTag())
              .add_jms()
              .format(tz.TZDateTime.from(at, zone))
        : formatInZone(context, at, zone);
    return l10n.experienceTimeInZone(text, zone.name);
  }

  static String? _stomach(AppLocalizations l10n, String? stored) =>
      switch (stored) {
        'empty' => l10n.importStomachEmpty,
        'quarter_full' => l10n.importStomachQuarterFull,
        'half_full' => l10n.importStomachHalfFull,
        'full' => l10n.importStomachFull,
        'very_full' => l10n.importStomachVeryFull,
        // Nothing, or a word of another version of the app: as it is.
        _ => stored,
      };
}

/// One field in both versions, read together.
class _Difference extends StatelessWidget {
  const new({required this.label, required this.here, required this.inFile});

  final String label;
  final String here;
  final String inFile;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final style = FigureStyles.of(context).time;
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(label, style: Theme.of(context).textTheme.titleSmall),
            Text(l10n.importQuestionHere(here), style: style),
            Text(l10n.importQuestionInFile(inFile), style: style),
          ],
        ),
      ),
    );
  }
}
