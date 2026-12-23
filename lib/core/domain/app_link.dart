// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:meta/meta.dart';
import 'package:zadrya/core/domain/uuid_v7_text.dart';

/// A place in the app that a widget, a notification or a Live Activity can
/// open (docs/adr/0056-deep-links.md). The set is closed, and a link carries
/// an id at most: never a substance, a title or a dose.
///
/// The text of a link is not a URL and not a location of the router. It has
/// no scheme and no host, so nothing outside the app can open one.
@immutable
sealed class AppLink {
  const new();

  static const _logIngestion = 'log-ingestion';
  static const _experiencePrefix = 'experience:';

  /// The link written as [text], or null when it is not exactly what
  /// [AppLink.text] writes. Nothing is trimmed, decoded or guessed.
  static AppLink? tryParse(String text) {
    if (text == _logIngestion) return const LogIngestionLink();
    if (!text.startsWith(_experiencePrefix)) return null;
    final id = text.substring(_experiencePrefix.length);
    return isUuidV7(id) ? ExperienceLink(id) : null;
  }

  /// The link as text, for the native side to keep and give back.
  String get text;
}

/// One experience of the journal, which may have been deleted since.
final class ExperienceLink extends AppLink {
  /// Creates the link to the experience [experienceId]. Throws when it is not
  /// a canonical UUIDv7, without repeating it in the error.
  new(this.experienceId) {
    if (!isUuidV7(experienceId)) {
      throw ArgumentError('not a canonical UUIDv7', 'experienceId');
    }
  }

  /// The experience's id.
  final String experienceId;

  @override
  String get text => '${AppLink._experiencePrefix}$experienceId';

  @override
  bool operator ==(Object other) =>
      other is ExperienceLink && other.experienceId == experienceId;

  @override
  int get hashCode => experienceId.hashCode;
}

/// The form that logs an ingestion, empty.
final class LogIngestionLink extends AppLink {
  /// Creates the link.
  const new();

  @override
  String get text => AppLink._logIngestion;
}
