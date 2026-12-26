// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:material_ui/material_ui.dart';
import 'package:zadrya/features/journal/application/journal_providers.dart';
import 'package:zadrya/features/journal/presentation/experience_actions.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

/// How long the undo of a whole experience is offered. Longer than that of an
/// item (`undoDuration`), because nothing is asked before the delete.
const experienceUndoDuration = Duration(seconds: 10);

/// Deletes the experience [id] with all it holds and offers the undo, for the
/// journal list and the experience screen
/// (docs/adr/0034-experience-screen.md, "Deleting an experience"). Says so when
/// it could not be deleted, or is not in the journal any more. Returns whether
/// it was deleted; [onUndone] is called once it is back.
Future<bool> deleteExperience(
  ScaffoldMessengerState messenger,
  AppLocalizations l10n,
  JournalUndo undo,
  String id, {
  VoidCallback? onUndone,
}) async {
  final DeletedRows deleted;
  try {
    deleted = await undo.deleteExperience(id);
  } on Object catch (error) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            error is RecordNotFound
                ? l10n.experienceNotFound
                : l10n.experienceDeleteFailed,
          ),
          persist: false,
        ),
      );
    return false;
  }
  ExperienceActions.showUndo(
    messenger,
    l10n,
    l10n.experienceDeletedWhole,
    () async {
      await undo.restore(deleted);
      onUndone?.call();
    },
    duration: experienceUndoDuration,
  );
  return true;
}
