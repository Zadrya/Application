// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/widgets/holds_tab.dart';
import 'package:zadrya/core/widgets/leave_own_route.dart';
import 'package:zadrya/features/journal/application/journal_providers.dart';
import 'package:zadrya/features/journal/domain/custom_substance_input.dart';
import 'package:zadrya/features/journal/domain/models/custom_substance.dart';
import 'package:zadrya/features/journal/presentation/substance_picker.dart';
import 'package:zadrya/features/settings/presentation/settings_widgets.dart';
import 'package:zadrya/features/substances/application/substance_catalog.dart';
import 'package:zadrya/features/substances/presentation/substance_widgets.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

/// Opens the form for a new substance of the user's own, called [name] at
/// first. Gives the substance to go on with: the new one, or the one of the
/// catalog or of the user's that the form offered instead; null when the
/// user went back.
Future<LogSubstance?> addOwnSubstance(BuildContext context, String name) =>
    Navigator.of(context).push<LogSubstance>(
      MaterialPageRoute(builder: (_) => OwnSubstanceForm(initialName: name)),
    );

/// The button that adds a substance of the user's own, called as the
/// [query] of the search it stands under.
class AddOwnSubstanceButton extends StatelessWidget {
  /// Creates the button.
  const new({required this.query, required this.onPressed, super.key});

  /// The search.
  final String query;

  /// Opens the form with the name.
  final void Function(String name) onPressed;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final name = cleanOwnLine(query);
    // A long search must not push "as your own substance" off the button.
    final shown = name.runes.length <= 30
        ? name
        : '${String.fromCharCodes(name.runes.take(29))}\u2026';
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton.icon(
          icon: const Icon(Icons.add),
          label: Text(
            name.isEmpty
                ? l10n.ownSubstanceAdd
                : l10n.ownSubstanceAddNamed(shown),
          ),
          onPressed: () => onPressed(name),
        ),
      ),
    );
  }
}

/// The form for a substance of the user's own: its name, unit and
/// description (docs/adr/0067-own-substances.md). Closes with the
/// [LogSubstance] to go on with.
class OwnSubstanceForm extends ConsumerStatefulWidget {
  /// Creates the form, for a new one or to change [editing].
  const new({this.initialName = '', this.editing, super.key});

  /// The name a new one starts with.
  final String initialName;

  /// The substance to change; null for a new one.
  final CustomSubstance? editing;

  @override
  ConsumerState<OwnSubstanceForm> createState() => _OwnSubstanceFormState();
}

class _OwnSubstanceFormState extends ConsumerState<OwnSubstanceForm>
    with LeaveOwnRoute<OwnSubstanceForm>, HoldsTab<OwnSubstanceForm> {
  late final _name = TextEditingController(
    text: widget.editing?.name ?? widget.initialName,
  );
  late final _unit = TextEditingController(text: widget.editing?.units);
  late final _description = TextEditingController(
    text: widget.editing?.description,
  );
  bool _submitted = false;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    for (final controller in [_name, _unit, _description]) {
      controller.addListener(() => setState(() {}));
    }
  }

  @override
  void dispose() {
    for (final controller in [_name, _unit, _description]) {
      controller.dispose();
    }
    super.dispose();
  }

  OwnTextError? get _nameError => ownLineError(
    _name.text,
    max: maxOwnNameLength,
    stored: widget.editing?.name,
  );

  OwnTextError? get _unitError =>
      ownUnitError(_unit.text, stored: widget.editing?.units);

  OwnTextError? get _descriptionError => ownDescriptionError(
    _description.text,
    stored: widget.editing?.description,
  );

  /// An empty field is only told once the user tried to save.
  String? _errorText(OwnTextError? error, String blank, int max) =>
      switch (error) {
        OwnTextError.tooLong => AppLocalizations.of(
          context,
        ).ownSubstanceTooLong(max),
        OwnTextError.notAUnit => AppLocalizations.of(
          context,
        ).ownSubstanceUnitNumber,
        OwnTextError.blank when _submitted => blank,
        _ => null,
      };

  Future<void> _save(CustomSubstance? namesake) async {
    setState(() {
      _submitted = true;
      _error = null;
    });
    if (_nameError != null ||
        _unitError != null ||
        _descriptionError != null ||
        namesake != null) {
      return;
    }
    final l10n = AppLocalizations.of(context);
    final repository = ref.read(customSubstanceRepositoryProvider);
    final editing = widget.editing;
    // What was not changed stays as it is stored, also when it would be
    // written in another way today.
    String kept(String typed, String? stored, String Function(String) clean) =>
        typed == stored ? typed : clean(typed);
    final name = kept(_name.text, editing?.name, cleanOwnLine);
    final units = kept(_unit.text, editing?.units, cleanOwnLine);
    final description = kept(
      _description.text,
      editing?.description,
      cleanOwnDescription,
    );
    setState(() => _saving = true);
    try {
      final CustomSubstance saved;
      if (editing == null) {
        saved = await repository.createSubstance(
          name: name,
          units: units,
          description: description,
        );
      } else {
        saved = CustomSubstance(
          id: editing.id,
          name: name,
          units: units,
          description: description,
        );
        await repository.updateSubstance(saved);
      }
      // Still saving on screen, so that a form that closes later never saves
      // twice.
      leaveOwnRoute(LogSubstance.custom(saved));
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = switch (error) {
          CustomSubstanceInUse() => l10n.ownSubstanceUnitLocked,
          RecordNotFound() => l10n.ownSubstanceGone,
          _ => l10n.ownSubstanceSaveFailed,
        };
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Semantics(
          header: true,
          child: Text(
            widget.editing == null
                ? l10n.ownSubstanceNewTitle
                : l10n.ownSubstanceEditTitle,
          ),
        ),
      ),
      // Without the catalog nobody could tell that the name is one of it.
      body: SafeArea(child: CatalogLoader(builder: _form)),
    );
  }

  Widget _form(BuildContext context, SubstanceCatalog catalog) {
    final l10n = AppLocalizations.of(context);
    final editing = widget.editing;
    final own = ref.watch(customSubstancesProvider);
    final use = editing == null
        ? null
        : ref.watch(customSubstanceUseProvider(editing.id));
    // Until it is known that nothing uses it, the unit cannot be changed.
    final unitLocked =
        editing != null &&
        (use!.hasError || use.value != (ingestions: 0, units: 0));
    final renamed = _name.text != editing?.name;
    final namesake = renamed
        ? ownNamesake(
            _name.text,
            own.value?.items ?? const [],
            exceptId: editing?.id,
          )
        : null;
    final fromCatalog = catalogNamesakes(
      _name.text,
      catalog.dataset.substances,
    );
    final canSave = !_saving && !own.hasError && own.hasValue;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        TextField(
          controller: _name,
          autocorrect: false,
          textCapitalization: TextCapitalization.sentences,
          textInputAction: TextInputAction.next,
          decoration: InputDecoration(
            labelText: l10n.ownSubstanceNameLabel,
            errorText: _errorText(
              _nameError,
              l10n.ownSubstanceNameRequired,
              maxOwnNameLength,
            ),
            errorMaxLines: 3,
          ),
        ),
        if (namesake != null)
          _Namesake(
            text: l10n.ownSubstanceNameTaken(namesake.name),
            // A substance being edited cannot become another one.
            action: editing == null
                ? l10n.ownSubstanceUse(namesake.name)
                : null,
            onPressed: _saving
                ? null
                : () => leaveOwnRoute(LogSubstance.custom(namesake)),
          )
        else
          for (final substance in fromCatalog)
            _Namesake(
              text: l10n.ownSubstanceInCatalog(substance.name),
              action: editing == null
                  ? l10n.ownSubstanceUseCatalog(substance.name)
                  : null,
              onPressed: _saving
                  ? null
                  : () => leaveOwnRoute(LogSubstance.catalog(substance)),
            ),
        const SizedBox(height: 16),
        TextField(
          controller: _unit,
          autocorrect: false,
          enabled: !unitLocked,
          textInputAction: TextInputAction.next,
          decoration: InputDecoration(
            labelText: l10n.ownSubstanceUnitLabel,
            helperText: unitLocked ? null : l10n.ownSubstanceUnitHelper,
            helperMaxLines: 3,
            errorText: _errorText(
              _unitError,
              l10n.ownSubstanceUnitRequired,
              maxOwnUnitLength,
            ),
            errorMaxLines: 3,
          ),
        ),
        if (unitLocked && !use.isLoading) ...[
          const SizedBox(height: 8),
          NoteText(l10n.ownSubstanceUnitLocked),
        ],
        const SizedBox(height: 16),
        TextField(
          controller: _description,
          textCapitalization: TextCapitalization.sentences,
          minLines: 3,
          maxLines: null,
          decoration: InputDecoration(
            labelText: l10n.ownSubstanceDescriptionLabel,
            alignLabelWithHint: true,
            errorText: _errorText(
              _descriptionError,
              '',
              maxOwnDescriptionLength,
            ),
            errorMaxLines: 3,
          ),
        ),
        const SizedBox(height: 16),
        NoteText(l10n.ownSubstanceNoData),
        const SizedBox(height: 16),
        if (own.hasError)
          Semantics(
            liveRegion: true,
            child: SettingsStatusLine(text: l10n.ownSubstancesUnreadable),
          ),
        if (_error case final error?)
          Semantics(liveRegion: true, child: SettingsStatusLine(text: error)),
        const SizedBox(height: 8),
        FilledButton(
          onPressed: canSave ? () => _save(namesake) : null,
          child: Text(
            fromCatalog.isEmpty || !renamed
                ? l10n.ownSubstanceSave
                : l10n.ownSubstanceSaveAnyway,
            textAlign: TextAlign.center,
          ),
        ),
      ],
    );
  }
}

/// Says that the typed name is the one of another substance, read aloud when
/// it appears, with a button to use that one when [action] is given.
class _Namesake extends StatelessWidget {
  const new({
    required this.text,
    required this.action,
    required this.onPressed,
  });

  final String text;
  final String? action;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          liveRegion: true,
          child: SettingsStatusLine(text: text, icon: Icons.info_outline),
        ),
        if (action case final action?)
          TextButton(onPressed: onPressed, child: Text(action)),
      ],
    ),
  );
}
