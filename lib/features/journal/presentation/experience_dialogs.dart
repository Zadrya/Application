// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:zadrya/core/theme/figure_styles.dart';
import 'package:zadrya/features/journal/domain/models/shulgin_rating.dart';
import 'package:zadrya/features/journal/presentation/substance_color_tile.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

/// The localized label of a Shulgin rating: its symbol and what it means,
/// so that a screen reader never reads a bare "plus plus".
String ratingLabel(AppLocalizations l10n, ShulginOption option) =>
    switch (option) {
      ShulginOption.minus => l10n.experienceRatingMinus,
      ShulginOption.plusMinus => l10n.experienceRatingPlusMinus,
      ShulginOption.plus => l10n.experienceRatingPlus,
      ShulginOption.twoPlus => l10n.experienceRatingTwoPlus,
      ShulginOption.threePlus => l10n.experienceRatingThreePlus,
      ShulginOption.fourPlus => l10n.experienceRatingFourPlus,
    };

/// [at] on the clock of [zone], with the date, in the current language.
String formatInZone(BuildContext context, DateTime at, tz.Location zone) {
  final locale = Localizations.localeOf(context).toLanguageTag();
  return DateFormat.yMMMd(locale).add_jm().format(tz.TZDateTime.from(at, zone));
}

/// The details of an experience as the dialog returns them.
typedef ExperienceDetails = ({String title, String location, String notes});

/// Asks for the title, location and notes; null when cancelled.
Future<ExperienceDetails?> showDetailsDialog(
  BuildContext context,
  ExperienceDetails initial,
) => showDialog<ExperienceDetails>(
  context: context,
  // A slip next to it would lose what was entered: Cancel or Back.
  barrierDismissible: false,
  builder: (_) => _DetailsDialog(initial),
);

class _DetailsDialog extends StatefulWidget {
  const new(this.initial);

  final ExperienceDetails initial;

  @override
  State<_DetailsDialog> createState() => _DetailsDialogState();
}

class _DetailsDialogState extends State<_DetailsDialog> {
  late final _title = TextEditingController(text: widget.initial.title);
  late final _location = TextEditingController(text: widget.initial.location);
  late final _notes = TextEditingController(text: widget.initial.notes);

  @override
  void dispose() {
    for (final controller in [_title, _location, _notes]) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final material = MaterialLocalizations.of(context);
    return AlertDialog(
      scrollable: true,
      title: Text(l10n.experienceEditDetails),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _title,
            decoration: InputDecoration(labelText: l10n.experienceTitleLabel),
          ),
          TextField(
            controller: _location,
            decoration: InputDecoration(
              labelText: l10n.experienceLocationLabel,
            ),
          ),
          TextField(
            controller: _notes,
            minLines: 2,
            maxLines: 6,
            decoration: InputDecoration(labelText: l10n.experienceNotesLabel),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(material.cancelButtonLabel),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop((
            title: _title.text,
            location: _location.text,
            notes: _notes.text,
          )),
          child: Text(l10n.experienceSave),
        ),
      ],
    );
  }
}

/// A rating as the dialog returns it.
typedef RatingInput = ({DateTime at, ShulginOption option});

/// Asks for a rating and its time, shown and picked in [zone]; null when
/// cancelled.
Future<RatingInput?> showRatingDialog(
  BuildContext context, {
  required DateTime at,
  required tz.Location zone,
  ShulginOption? option,
}) => showDialog<RatingInput>(
  context: context,
  // A slip next to it would lose what was entered: Cancel or Back.
  barrierDismissible: false,
  builder: (_) => _RatingDialog(at: at, zone: zone, option: option),
);

class _RatingDialog extends StatefulWidget {
  const new({required this.at, required this.zone, this.option});

  final DateTime at;
  final tz.Location zone;
  final ShulginOption? option;

  @override
  State<_RatingDialog> createState() => _RatingDialogState();
}

class _RatingDialogState extends State<_RatingDialog> {
  late DateTime _at = widget.at;
  late ShulginOption? _option = widget.option;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final material = MaterialLocalizations.of(context);
    return AlertDialog(
      scrollable: true,
      title: Text(l10n.experienceRatingLabel),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _TimeTile(
            at: _at,
            zone: widget.zone,
            onChanged: (at) => setState(() => _at = at),
          ),
          RadioGroup<ShulginOption>(
            groupValue: _option,
            onChanged: (value) => setState(() => _option = value),
            child: Column(
              children: [
                for (final option in ShulginOption.values)
                  RadioListTile<ShulginOption>(
                    contentPadding: EdgeInsets.zero,
                    value: option,
                    title: Text(ratingLabel(l10n, option)),
                  ),
              ],
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(material.cancelButtonLabel),
        ),
        FilledButton(
          onPressed: _option == null
              ? null
              : () => Navigator.of(context).pop((at: _at, option: _option!)),
          child: Text(l10n.experienceSave),
        ),
      ],
    );
  }
}

/// A timed note as the dialog returns it.
typedef NoteInput = ({
  DateTime at,
  String text,
  int colorArgb,
  bool showInTimeline,
});

/// Asks for a timed note, its time (in [zone]), color and visibility; null when
/// cancelled. [editing] says whether the note exists already.
Future<NoteInput?> showNoteDialog(
  BuildContext context, {
  required NoteInput initial,
  required tz.Location zone,
  required bool editing,
}) => showDialog<NoteInput>(
  context: context,
  // A slip next to it would lose what was entered: Cancel or Back.
  barrierDismissible: false,
  builder: (_) => _NoteDialog(initial: initial, zone: zone, editing: editing),
);

class _NoteDialog extends StatefulWidget {
  const new({required this.initial, required this.zone, required this.editing});

  final NoteInput initial;
  final tz.Location zone;
  final bool editing;

  @override
  State<_NoteDialog> createState() => _NoteDialogState();
}

class _NoteDialogState extends State<_NoteDialog> {
  late DateTime _at = widget.initial.at;
  late bool _show = widget.initial.showInTimeline;
  late int _color = widget.initial.colorArgb;
  late final _text = TextEditingController(text: widget.initial.text);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final material = MaterialLocalizations.of(context);
    final empty = _text.text.trim().isEmpty;
    return AlertDialog(
      scrollable: true,
      title: Text(
        widget.editing
            ? l10n.experienceEditTimedNote
            : l10n.experienceAddTimedNote,
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _TimeTile(
            at: _at,
            zone: widget.zone,
            onChanged: (at) => setState(() => _at = at),
          ),
          TextField(
            controller: _text,
            minLines: 1,
            maxLines: 6,
            decoration: InputDecoration(
              labelText: l10n.experienceNoteTextLabel,
            ),
            onChanged: (_) => setState(() {}),
          ),
          NoteColorTile(
            argb: _color,
            onPicked: (argb) => setState(() => _color = argb),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(l10n.experienceNoteShowInTimeline),
            value: _show,
            onChanged: (value) => setState(() => _show = value),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(material.cancelButtonLabel),
        ),
        FilledButton(
          // A note says something: an empty one is refused.
          onPressed: empty
              ? null
              : () => Navigator.of(context).pop((
                  at: _at,
                  text: _text.text,
                  colorArgb: _color,
                  showInTimeline: _show,
                )),
          child: Text(l10n.experienceSave),
        ),
      ],
    );
  }
}

/// The time of a rating or note, picked on the clock of [zone].
class _TimeTile extends StatelessWidget {
  const new({required this.at, required this.zone, required this.onChanged});

  final DateTime at;
  final tz.Location zone;
  final ValueChanged<DateTime> onChanged;

  Future<void> _pick(BuildContext context) async {
    final local = tz.TZDateTime.from(at, zone);
    final date = await showDatePicker(
      context: context,
      initialDate: DateTime(local.year, local.month, local.day),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (date == null || !context.mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: local.hour, minute: local.minute),
    );
    if (time == null) return;
    final picked = tz.TZDateTime(
      zone,
      date.year,
      date.month,
      date.day,
      time.hour,
      time.minute,
    );
    onChanged(
      DateTime.fromMillisecondsSinceEpoch(
        picked.millisecondsSinceEpoch,
        isUtc: true,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      minTileHeight: 48,
      title: Text(l10n.experienceTimeLabel),
      subtitle: Text(
        l10n.experienceTimeInZone(formatInZone(context, at, zone), zone.name),
        style: FigureStyles.of(context).time,
      ),
      trailing: const Icon(Icons.edit_calendar_outlined),
      onTap: () => _pick(context),
    );
  }
}
