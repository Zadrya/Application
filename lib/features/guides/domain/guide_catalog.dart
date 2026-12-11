// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:meta/meta.dart';
import 'package:zadrya/features/dataset/domain/strict_json.dart';

/// The guide content of one language is not a catalog the app accepts.
final class GuideFormatException implements Exception {
  /// Creates the exception with what is wrong, in English.
  const new(this.message);

  /// What is wrong, for logs and tests (never shown to the user).
  final String message;

  @override
  String toString() => 'GuideFormatException: $message';
}

/// One block of a guide, shown in the order of the file
/// (docs/adr/0028-guides.md).
@immutable
sealed class GuideBlock {
  const new();
}

/// A section heading.
final class GuideHeading extends GuideBlock {
  /// Creates a heading.
  const new(this.text);

  /// The heading text.
  final String text;
}

/// A paragraph of text.
final class GuideParagraph extends GuideBlock {
  /// Creates a paragraph.
  const new(this.text);

  /// The paragraph text.
  final String text;
}

/// A bullet list, whose order does not matter.
final class GuideBullets extends GuideBlock {
  /// Creates a bullet list.
  const new(this.items);

  /// The items, at least one.
  final List<String> items;
}

/// Numbered steps, to be followed in order.
final class GuideSteps extends GuideBlock {
  /// Creates a list of steps.
  const new(this.items);

  /// The steps, at least one.
  final List<String> items;
}

/// A link to a page outside the app. The app never opens it by itself.
final class GuideLink extends GuideBlock {
  /// Creates a link.
  const new({required this.label, required this.url});

  /// What the page is.
  final String label;

  /// The address: https, with a host, no user information, default port.
  final Uri url;
}

/// A source a guide is adapted from, with the license of that source.
@immutable
final class GuideSource {
  /// Creates a source.
  const new({required this.name, required this.url, required this.license});

  /// Name of the source.
  final String name;

  /// Address of the source (same rules as [GuideLink.url]).
  final Uri url;

  /// License of the source, an SPDX identifier.
  final String license;

  @override
  bool operator ==(Object other) =>
      other is GuideSource &&
      other.name == name &&
      other.url == url &&
      other.license == license;

  @override
  int get hashCode => Object.hash(name, url, license);
}

/// One guide in one language.
@immutable
final class Guide {
  /// Creates a guide.
  const new({
    required this.id,
    required this.title,
    required this.summary,
    required this.blocks,
    required this.sources,
  });

  /// Stable identifier, the same in every language and used in the route.
  final String id;

  /// The guide's title.
  final String title;

  /// One sentence shown in the list.
  final String summary;

  /// The content, at least one block.
  final List<GuideBlock> blocks;

  /// Where the content comes from, at least one source.
  final List<GuideSource> sources;
}

/// Every guide of one language, in display order.
@immutable
final class GuideCatalog {
  /// Creates a catalog.
  const new({required this.language, required this.guides});

  /// The two-letter language code of the text.
  final String language;

  /// The guides, at least one, with distinct ids.
  final List<Guide> guides;

  /// The guide with [id], or null when this catalog has none.
  Guide? guide(String id) {
    for (final guide in guides) {
      if (guide.id == id) return guide;
    }
    return null;
  }
}

/// Parses the guide catalog of one language from its JSON [text]
/// (docs/adr/0028-guides.md).
///
/// It fails closed: a malformed document, an unknown key or kind of block,
/// a blank text, an empty list, a repeated id, a guide without sources or a
/// link that is not a plain https address throws a [GuideFormatException],
/// so the app never shows a catalog in part.
GuideCatalog parseGuideCatalog(String text) {
  final Object? json;
  try {
    json = parseStrictJsonText(text);
  } on StrictJsonException catch (error) {
    throw GuideFormatException('not valid JSON: ${error.message}');
  }
  return readGuideCatalog(json);
}

/// Reads a catalog from already parsed [json], with the rules of
/// [parseGuideCatalog].
GuideCatalog readGuideCatalog(Object? json) {
  final map = _object(json, 'the catalog is not a JSON object');
  _onlyKeys(map, const {'language', 'guides'}, 'the catalog');
  final language = _text(map, 'language', '');
  if (!RegExp(r'^[a-z]{2}$').hasMatch(language)) {
    throw const GuideFormatException(
      '"language" is not a two-letter language code',
    );
  }
  final rawGuides = _list(map, 'guides', '');
  if (rawGuides.isEmpty) {
    throw const GuideFormatException('the catalog has no guides');
  }
  final ids = <String>{};
  final guides = <Guide>[];
  for (final raw in rawGuides) {
    final guide = _guide(raw);
    if (!ids.add(guide.id)) {
      throw GuideFormatException('guide id "${guide.id}" is repeated');
    }
    guides.add(guide);
  }
  return GuideCatalog(language: language, guides: List.unmodifiable(guides));
}

final _id = RegExp(r'^[a-z0-9]+(-[a-z0-9]+)*$');

Guide _guide(Object? raw) {
  final map = _object(raw, 'a guide is not a JSON object');
  final id = _text(map, 'id', 'a guide: ');
  if (!_id.hasMatch(id)) {
    throw GuideFormatException(
      'guide id "$id" is not lowercase words joined by hyphens',
    );
  }
  final where = 'guide "$id"';
  _onlyKeys(map, const {'id', 'title', 'summary', 'blocks', 'sources'}, where);
  final title = _text(map, 'title', '$where: ');
  final summary = _text(map, 'summary', '$where: ');
  final rawBlocks = _list(map, 'blocks', '$where: ');
  if (rawBlocks.isEmpty) throw GuideFormatException('$where has no blocks');
  final rawSources = _list(map, 'sources', '$where: ');
  if (rawSources.isEmpty) throw GuideFormatException('$where has no sources');
  return Guide(
    id: id,
    title: title,
    summary: summary,
    blocks: List.unmodifiable([
      for (final (index, block) in rawBlocks.indexed)
        _block(block, '$where, block ${index + 1}'),
    ]),
    sources: List.unmodifiable([
      for (final (index, source) in rawSources.indexed)
        _source(source, '$where, source ${index + 1}'),
    ]),
  );
}

GuideBlock _block(Object? raw, String where) {
  final map = _object(raw, '$where: a block is not a JSON object');
  if (map.length != 1) {
    throw GuideFormatException('$where: a block has exactly one key');
  }
  final prefix = '$where: ';
  return switch (map.keys.single) {
    'heading' => GuideHeading(_text(map, 'heading', prefix)),
    'paragraph' => GuideParagraph(_text(map, 'paragraph', prefix)),
    'bullets' => GuideBullets(_items(map, 'bullets', prefix)),
    'steps' => GuideSteps(_items(map, 'steps', prefix)),
    'link' => _link(map['link'], where),
    final kind => throw GuideFormatException(
      '${prefix}an unknown kind "$kind"',
    ),
  };
}

GuideLink _link(Object? raw, String where) {
  final map = _object(raw, '$where: "link" is not a JSON object');
  _onlyKeys(map, const {'label', 'url'}, '$where, the link');
  return GuideLink(
    label: _text(map, 'label', '$where: '),
    url: _address(_text(map, 'url', '$where: '), where),
  );
}

GuideSource _source(Object? raw, String where) {
  final map = _object(raw, '$where is not a JSON object');
  _onlyKeys(map, const {'name', 'url', 'license'}, where);
  return GuideSource(
    name: _text(map, 'name', '$where: '),
    url: _address(_text(map, 'url', '$where: '), where),
    license: _text(map, 'license', '$where: '),
  );
}

Uri _address(String text, String where) {
  final uri = Uri.tryParse(text);
  if (uri == null ||
      uri.scheme != 'https' ||
      uri.host.isEmpty ||
      uri.userInfo.isNotEmpty ||
      uri.hasPort) {
    throw GuideFormatException('$where: "$text" is not an https address');
  }
  return uri;
}

Map<String, Object?> _object(Object? value, String message) =>
    value is Map<String, Object?> ? value : throw GuideFormatException(message);

void _onlyKeys(Map<String, Object?> map, Set<String> allowed, String where) {
  for (final key in map.keys) {
    if (!allowed.contains(key)) {
      throw GuideFormatException('$where has an unknown key "$key"');
    }
  }
}

String _text(Map<String, Object?> map, String key, String prefix) {
  final value = map[key];
  if (value is! String) {
    throw GuideFormatException('$prefix"$key" is missing or not text');
  }
  if (value.trim().isEmpty) {
    throw GuideFormatException('$prefix"$key" is blank');
  }
  return value;
}

List<Object?> _list(Map<String, Object?> map, String key, String prefix) {
  final value = map[key];
  return value is List<Object?>
      ? value
      : throw GuideFormatException('$prefix"$key" is missing or not an array');
}

List<String> _items(Map<String, Object?> map, String key, String prefix) {
  final raw = _list(map, key, prefix);
  if (raw.isEmpty) throw GuideFormatException('$prefix"$key" is empty');
  return List.unmodifiable([
    for (final (index, item) in raw.indexed)
      if (item is String && item.trim().isNotEmpty)
        item
      else
        throw GuideFormatException(
          '$prefix"$key" item ${index + 1} is '
          '${item is String ? 'blank' : 'not text'}',
        ),
  ]);
}
