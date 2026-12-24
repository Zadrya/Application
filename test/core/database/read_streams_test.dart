// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The files that may call `keepReadErrors` themselves; every other one goes
/// through the function they build on it, `journalStream` or
/// `SettingsRepository.watch`.
const wrappers = {
  'lib/core/database/read_errors.dart',
  'lib/features/journal/data/journal_store.dart',
  'lib/features/settings/data/settings_repository.dart',
};

/// The ways to a Drift query stream. Drift's `watch` takes no argument, or
/// only named ones (`managers.x.watch(distinct: false)`), and Riverpod's always
/// takes one without a name, so any other call and a tear-off are Drift's.
final driftStream = RegExp(
  [
    r'\.\s*watch\s*\(\s*(\)|\w+\s*:)',
    r'\.\s*watch\b(?!\s*[(<])',
    r'\.\s*watchSingle(OrNull)?\b',
    r'\.\s*tableUpdates\b',
    r'\bcreateStream\b',
  ].join('|'),
);

final _comment = RegExp(r'^\s*//.*$', multiLine: true);

/// The Drift query streams of [source], the text of the file at [path], that
/// are not an argument of `journalStream`, or of `keepReadErrors` in one of
/// [wrappers]. A stream that is wrapped later, through a variable, counts too:
/// a doubt gives a false alarm.
List<String> looseStreams(String source, {String path = 'lib/a.dart'}) {
  final code = source.replaceAll(_comment, '');
  final wrapper = RegExp(
    wrappers.contains(path)
        ? r'\b(journalStream|keepReadErrors)(<[^()]*>)?\('
        : r'\bjournalStream(<[^()]*>)?\(',
  );
  final wrapped = [
    for (final call in wrapper.allMatches(code))
      (call.end, _closing(code, call.end)),
  ];
  return [
    for (final use in driftStream.allMatches(code))
      if (!wrapped.any((w) => w.$1 <= use.start && use.end <= w.$2)) use[0]!,
    if (!wrappers.contains(path))
      for (final use in RegExp(r'\bkeepReadErrors\b').allMatches(code)) use[0]!,
  ];
}

/// Where the parenthesis opened just before [start] is closed.
int _closing(String code, int start) {
  var depth = 1;
  for (var i = start; i < code.length; i++) {
    if (code[i] == '(') depth++;
    if (code[i] == ')' && --depth == 0) return i;
  }
  return start;
}

/// A read stream that is not wrapped is read in a loop when its table cannot
/// be (docs/adr/0026-journal-data-layer.md), and holds the database open
/// during a wipe while it is paused (docs/adr/0043-wiping-all-data.md).
void main() {
  group('the guard', () {
    for (final snippet in [
      'Stream<int> a() => query.watch().map(f);',
      'final s = query\n    .watch();',
      'final s = (select(t)..where(f)).watchSingle();',
      'final s = query.watchSingleOrNull();',
      'final s = db.managers.settings.watch(distinct: false);',
      'final s = db.managers.settings.watch(\n  limit: 1);',
      'final make = query.watch;',
      'final make = query.watchSingle;',
      'final s = db.tableUpdates();',
      'final s = db.createStream(fetcher);',
      'journalStream(_database, a); query.watch();',
      'final s = f(journalStream(_database, a), query.watch());',
      'final s = query.watch(); return journalStream(_database, s);',
      'keepReadErrors(_database, query.watch())',
      '// journalStream(\nquery.watch();',
    ]) {
      test(
        'catches ${snippet.replaceAll('\n', ' | ')}',
        () => expect(looseStreams(snippet), isNotEmpty),
      );
    }

    for (final snippet in [
      'journalStream(_database, query.watch().map((r) => g(r)))',
      'journalStream<int>(\n  _database,\n  (select(t)).watchSingle())',
      'final a = ref.watch(settingsRepositoryProvider);',
      'ref.watch(settingsRepositoryProvider).watch(SettingKey.journalView)',
      'final s = ref.watch<int>(provider);',
      'final s = ref.watch(family(id: 1));',
      '  /// Never query.watch() here.',
      'final w = Stopwatch();',
    ]) {
      test(
        'allows ${snippet.replaceAll('\n', ' | ')}',
        () => expect(looseStreams(snippet), isEmpty),
      );
    }

    test('allows keepReadErrors in the files that wrap it', () {
      const source = 'keepReadErrors(_database, query.watchSingleOrNull())';
      expect(looseStreams(source, path: wrappers.last), isEmpty);
      expect(looseStreams('query.watch()', path: wrappers.last), isNotEmpty);
    });
  });

  test('every Drift query stream of lib/ is wrapped', () {
    final loose = <String, List<String>>{};
    var streams = 0;
    for (final file in Directory('lib').listSync(recursive: true)) {
      if (file is! File || !file.path.endsWith('.dart')) continue;
      final path = file.path.replaceAll(r'\', '/');
      final source = file.readAsStringSync();
      streams += driftStream.allMatches(source).length;
      final found = looseStreams(source, path: path);
      if (found.isNotEmpty) loose[path] = found;
    }
    expect(loose, isEmpty);
    expect(streams, greaterThan(5), reason: 'the pattern still finds them');
  });
}
