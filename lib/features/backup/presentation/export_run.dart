// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/features/backup/application/export_service.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

/// Runs one export at a time for a screen, and abandons it as soon as the
/// user leaves the screen, before its exit animation (docs/adr/0045-export-flow-and-plain-json-warning.md, "While the
/// export runs").
mixin ExportRun<W extends ConsumerStatefulWidget> on ConsumerState<W> {
  ExportCancellation? _running;
  ExportStage _stage = ExportStage.reading;
  ExportFailed? _failure;
  ModalRoute<Object?>? _route;
  bool _left = false;

  /// Whether an export is under way.
  bool get isExporting => _running != null;

  /// Where the export under way is.
  ExportStage get exportStage => _stage;

  /// Why the last export stopped, until the next one starts.
  ExportFailed? get exportFailure => _failure;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route == null || identical(route, _route)) return;
    _route = route;
    // Completes when the route is popped or removed, however that happens:
    // Back, a swipe or the router. dispose() comes only after the exit
    // animation, late enough for a share sheet to open.
    unawaited(route.popped.then((_) => _leave()));
  }

  void _leave() {
    _left = true;
    _running?.cancel();
  }

  /// Exports [request]. Returns how it ended, or null when the user
  /// cancelled or left, or when another export is under way.
  ///
  /// Not async, so that nothing here holds the password of [request] while
  /// the share sheet is open: the service lets go of it before that.
  Future<ExportResult?> runExport(ExportRequest request) {
    if (isExporting || _left) return Future.value();
    final run = ExportCancellation();
    setState(() {
      _running = run;
      _stage = ExportStage.reading;
      _failure = null;
    });
    return _follow(
      run,
      ref
          .read(exportServiceProvider)
          .export(
            request,
            cancellation: run,
            onStage: (stage) {
              if (mounted && identical(_running, run)) {
                setState(() => _stage = stage);
              }
            },
          ),
    );
  }

  Future<ExportResult?> _follow(
    ExportCancellation run,
    Future<ExportResult> export,
  ) async {
    final result = await export;
    if (!mounted || _left || !identical(_running, run)) return null;
    setState(() {
      _running = null;
      _failure = result is ExportFailed ? result : null;
    });
    return result;
  }

  /// Abandons the export under way and goes back to the form. Does nothing
  /// once the share sheet is open: the file may be shared, so "No file was
  /// shared" could be false.
  void cancelExport() {
    final run = _running;
    if (run == null || _stage == ExportStage.sharing) return;
    run.cancel();
    setState(() => _running = null);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(AppLocalizations.of(context).exportCancelled)),
    );
  }

  @override
  void dispose() {
    _running?.cancel();
    super.dispose();
  }
}

/// What to tell the user once the share sheet closed, or null for a result
/// that says nothing here. It never claims that a backup was saved
/// (ADR 0045, "What the app claims afterwards").
String? exportResultMessage(AppLocalizations l10n, ExportResult? result) =>
    switch (result) {
      ExportShared() => l10n.exportShared,
      ExportNotShared() => l10n.exportNotShared,
      ExportUnconfirmed() => l10n.exportUnconfirmed,
      ExportCancelled() || ExportFailed() || null => null,
    };

/// The export under way: its stage in words, an indicator and, until the
/// share sheet opens, Cancel.
class ExportProgressView extends StatelessWidget {
  /// Shows [stage].
  const new({required this.stage, required this.onCancel, super.key});

  /// Where the export is.
  final ExportStage stage;

  /// Abandons the export.
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const ExcludeSemantics(child: CircularProgressIndicator()),
            const SizedBox(height: 24),
            Semantics(
              container: true,
              liveRegion: true,
              child: Text(
                switch (stage) {
                  ExportStage.reading => l10n.exportStageReading,
                  ExportStage.encrypting => l10n.exportStageEncrypting,
                  ExportStage.sharing => l10n.exportStageSharing,
                },
                style: Theme.of(context).textTheme.bodyLarge,
                textAlign: TextAlign.center,
              ),
            ),
            if (stage != ExportStage.sharing) ...[
              const SizedBox(height: 24),
              OutlinedButton(
                onPressed: onCancel,
                child: Text(
                  MaterialLocalizations.of(context).cancelButtonLabel,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Why the last export stopped: an icon and words, with the counts by table
/// of the rows that could not be read (ADR 0040), never their content.
class ExportFailureView extends StatelessWidget {
  /// Shows [failure] of an export that was [encrypted] or not.
  const new(this.failure, {required this.encrypted, super.key});

  /// The failure.
  final ExportFailed failure;

  /// Whether the file would have been encrypted.
  final bool encrypted;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final body = theme.textTheme.bodyMedium!.copyWith(
      color: theme.colorScheme.onSurface,
    );
    return Semantics(
      container: true,
      liveRegion: true,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 24),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ExcludeSemantics(
              child: Icon(Icons.error_outline, color: theme.colorScheme.error),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.exportFailedTitle,
                    style: theme.textTheme.titleMedium,
                  ),
                  const SizedBox(height: 4),
                  Text(_message(l10n), style: body),
                  for (final MapEntry(key: table, value: count)
                      in failure.unreadableRows.entries)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(_rows(l10n, table, count), style: body),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _message(AppLocalizations l10n) => switch (failure.problem) {
    ExportProblem.unreadableRows => l10n.exportFailedRows,
    ExportProblem.invalidDocument => l10n.exportFailedInvalid,
    ExportProblem.journalUnavailable => l10n.exportFailedJournal,
    ExportProblem.tooLarge =>
      encrypted ? l10n.exportFailedTooLarge : l10n.exportFailedTooLargePlain,
    ExportProblem.diskFull => l10n.exportFailedDiskFull,
    ExportProblem.fileFailed => l10n.exportFailedFile,
    ExportProblem.shareFailed => l10n.exportFailedShare,
    ExportProblem.unexpected => l10n.exportFailedUnexpected,
  };

  // The table names of schema v1, as the snapshot counts them.
  String _rows(AppLocalizations l10n, String table, int count) =>
      switch (table) {
        'experience' => l10n.exportRowsExperiences(count),
        'ingestion' => l10n.exportRowsIngestions(count),
        'shulgin_rating' => l10n.exportRowsRatings(count),
        'timed_note' => l10n.exportRowsNotes(count),
        'custom_substance' => l10n.exportRowsSubstances(count),
        'custom_unit' => l10n.exportRowsUnits(count),
        'substance_color' => l10n.exportRowsColors(count),
        'reminder' => l10n.exportRowsReminders(count),
        _ => l10n.exportRowsOther(count),
      };
}
