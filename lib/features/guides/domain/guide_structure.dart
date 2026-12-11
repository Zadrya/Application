// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:zadrya/features/guides/domain/guide_catalog.dart';

/// The differences in structure between the catalogs of two languages,
/// [a] and [b], in English for tests and logs; empty when a translation
/// changes only text (docs/adr/0028-guides.md).
///
/// Both must hold the same guide ids in the same order and, for each guide,
/// the same number of blocks, the same kind of block at each position, the
/// same number of items in each list, the same address in each link and the
/// same sources (address and license, in order). Titles, summaries,
/// headings, paragraphs, items, link labels and source names are the
/// translated text and are not compared.
List<String> guideStructureMismatches(GuideCatalog a, GuideCatalog b) {
  final (la, lb) = (a.language, b.language);
  final idsA = [for (final guide in a.guides) guide.id];
  final idsB = [for (final guide in b.guides) guide.id];
  final mismatches = <String>[
    for (final id in idsA)
      if (!idsB.contains(id)) 'guide "$id" is missing in $lb',
    for (final id in idsB)
      if (!idsA.contains(id)) 'guide "$id" is missing in $la',
  ];
  final commonA = [
    for (final id in idsA)
      if (idsB.contains(id)) id,
  ];
  final commonB = [
    for (final id in idsB)
      if (idsA.contains(id)) id,
  ];
  if (commonA.join(',') != commonB.join(',')) {
    mismatches.add(
      'the guides are in another order: ${commonA.join(', ')} in $la and '
      '${commonB.join(', ')} in $lb',
    );
  }
  for (final id in commonA) {
    final ga = a.guide(id)!;
    final gb = b.guide(id)!;
    final where = 'guide "$id"';
    if (ga.blocks.length != gb.blocks.length) {
      mismatches.add(
        '$where: ${ga.blocks.length} blocks in $la and '
        '${gb.blocks.length} in $lb',
      );
    }
    for (var i = 0; i < ga.blocks.length && i < gb.blocks.length; i++) {
      final difference = _blockDifference(ga.blocks[i], gb.blocks[i], la, lb);
      if (difference != null) {
        mismatches.add('$where, block ${i + 1}: $difference');
      }
    }
    if (!_sameSources(ga.sources, gb.sources)) {
      mismatches.add('$where: the sources differ between $la and $lb');
    }
  }
  return mismatches;
}

String? _blockDifference(GuideBlock a, GuideBlock b, String la, String lb) {
  final (ka, kb) = (_kind(a), _kind(b));
  if (ka != kb) return '$ka in $la and $kb in $lb';
  return switch ((a, b)) {
    (GuideBullets(items: final ia), GuideBullets(items: final ib)) ||
    (GuideSteps(items: final ia), GuideSteps(items: final ib))
        when ia.length != ib.length =>
      '${ia.length} items in $la and ${ib.length} in $lb',
    (GuideLink(url: final ua), GuideLink(url: final ub)) when ua != ub =>
      'links to $ua in $la and $ub in $lb',
    _ => null,
  };
}

String _kind(GuideBlock block) => switch (block) {
  GuideHeading() => 'a heading',
  GuideParagraph() => 'a paragraph',
  GuideBullets() => 'a bullet list',
  GuideSteps() => 'a list of steps',
  GuideLink() => 'a link',
};

bool _sameSources(List<GuideSource> a, List<GuideSource> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i].url != b[i].url || a[i].license != b[i].license) return false;
  }
  return true;
}
