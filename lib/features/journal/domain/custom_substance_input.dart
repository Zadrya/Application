// SPDX-License-Identifier: GPL-3.0-or-later

/// The text rules of the form for the user's own substances, and which name
/// is already taken (docs/adr/0067-own-substances.md).
library;

import 'package:zadrya/features/dataset/domain/models/substance_dataset.dart';
import 'package:zadrya/features/journal/domain/models/custom_substance.dart';
import 'package:zadrya/features/substances/domain/catalog/catalog_search.dart';

/// The longest name, in code points: what a widget, a notification and a
/// Live Activity show whole (`maxSurfaceNameLength`, ADR 0053).
const maxOwnNameLength = 60;

/// The longest unit, in code points: it stands next to every dose.
const maxOwnUnitLength = 20;

/// The longest description, in code points.
const maxOwnDescriptionLength = 1000;

/// Why a typed text cannot be saved.
enum OwnTextError {
  /// Nothing anyone can see.
  blank,

  /// Longer than the limit.
  tooLong,

  /// A unit that starts with a number, or has no letter.
  notAUnit,
}

/// Characters that show nothing, but reorder the text around them, or make
/// two names look the same: controls, zero-width spaces, soft hyphens and the
/// marks of writing direction. The joiners stay, emoji and some scripts need
/// them.
final RegExp _invisible = RegExp(
  r'[\p{Cc}\u00AD\u200B\u200E\u200F\u202A-\u202E\u2060-\u2069\uFEFF]',
  unicode: true,
);

/// A character someone can see.
final RegExp _visible = RegExp(r'[\p{L}\p{N}\p{P}\p{S}]', unicode: true);

/// A typed name or unit as it is stored: one line, without the invisible
/// characters, trimmed, and every run of white space made one space.
String cleanOwnLine(String typed) => typed
    .replaceAll(RegExp(r'\s+'), ' ')
    .replaceAll(_invisible, '')
    .replaceAll(RegExp(' +'), ' ')
    .trim();

/// A typed description as it is stored: its lines stay, without the invisible
/// characters, and trimmed.
String cleanOwnDescription(String typed) => typed
    .replaceAll(RegExp(r'\r\n?'), '\n')
    .split('\n')
    .map((line) => line.replaceAll(_invisible, '').trimRight())
    .join('\n')
    .trim();

/// Why the name or unit [typed] cannot be saved, or null: it needs something
/// to see, and [max] code points at most. A [stored] value that is still the
/// same is always accepted: an import may have brought a longer one.
OwnTextError? ownLineError(String typed, {required int max, String? stored}) {
  if (stored != null && typed == stored) return null;
  final cleaned = cleanOwnLine(typed);
  if (!_visible.hasMatch(cleaned)) return OwnTextError.blank;
  return cleaned.runes.length > max ? OwnTextError.tooLong : null;
}

/// The first letter, percent sign or number of a unit.
final RegExp _unitStart = RegExp(r'[\p{L}%‰\p{N}]', unicode: true);

final RegExp _number = RegExp(r'\p{N}', unicode: true);

/// Why the unit [typed] cannot be saved, or null: it follows [ownLineError],
/// and starts with a letter or a percent sign, not a number. It stands after
/// every dose, so 1 of a "100 mg" would read "1 100 mg".
OwnTextError? ownUnitError(String typed, {String? stored}) {
  if (stored != null && typed == stored) return null;
  final error = ownLineError(typed, max: maxOwnUnitLength);
  if (error != null) return error;
  final start = _unitStart.stringMatch(cleanOwnLine(typed));
  return start == null || _number.hasMatch(start)
      ? OwnTextError.notAUnit
      : null;
}

/// Why the description [typed] cannot be saved, or null: it may be empty, and
/// otherwise follows [ownLineError].
OwnTextError? ownDescriptionError(String typed, {String? stored}) {
  if (stored != null && typed == stored) return null;
  return cleanOwnDescription(typed).runes.length > maxOwnDescriptionLength
      ? OwnTextError.tooLong
      : null;
}

/// [name] as names are compared: without case, accents, spaces and
/// punctuation, as in the search, or the cleaned text when that leaves
/// nothing (a name of symbols only).
String _comparable(String name) {
  final folded = foldForSearch(name);
  return folded.isEmpty ? cleanOwnLine(name) : folded;
}

/// The first of [own], other than the one with [exceptId], whose name cannot
/// be told from [name]; null when there is none.
CustomSubstance? ownNamesake(
  String name,
  Iterable<CustomSubstance> own, {
  String? exceptId,
}) {
  final key = _comparable(name);
  if (key.isEmpty) return null;
  for (final substance in own) {
    if (substance.id != exceptId && _comparable(substance.name) == key) {
      return substance;
    }
  }
  return null;
}

/// The substances of [catalog] whose name is [name], compared as in
/// [ownNamesake]; else those with such an alias, in the order of the catalog.
List<Substance> catalogNamesakes(String name, Iterable<Substance> catalog) {
  final key = _comparable(name);
  if (key.isEmpty) return const [];
  final named = [
    for (final s in catalog)
      if (_comparable(s.name) == key) s,
  ];
  if (named.isNotEmpty) return named;
  return [
    for (final s in catalog)
      if (s.aliases.any((alias) => _comparable(alias) == key)) s,
  ];
}
