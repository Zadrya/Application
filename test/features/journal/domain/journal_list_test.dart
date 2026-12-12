// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/features/journal/domain/journal_list.dart';
import 'package:zadrya/features/journal/domain/models/experience.dart';
import 'package:zadrya/features/journal/domain/models/ingestion.dart';
import 'package:zadrya/features/journal/domain/models/ingestion_route.dart';

final Map<String, Object?> fixture = jsonDecode(
  File('test/fixtures/journal_list/journal_list.json').readAsStringSync(),
) as Map<String, Object?>;

/// The UUIDv7 of a short fixture identifier (`e1`, `i2`, `c1`): a larger
/// number gives a larger identifier.
String uuid(String short) {
  assert(RegExp(r'^[eic][0-9]+$').hasMatch(short), short);
  final kind = switch (short[0]) {
    'e' => 'e',
    'i' => 'a',
    _ => 'c',
  };
  return '019ad2a0-0000-7000-8000-$kind'
      '${short.substring(1).padLeft(11, '0')}';
}

/// A substance reference: a custom substance's id for `c<n>`.
String substanceRef(String s) => RegExp(r'^c[0-9]+$').hasMatch(s) ? uuid(s) : s;

Experience experienceFrom(Map<String, Object?> json) => Experience(
  id: uuid(json['id']! as String),
  createdAt: DateTime.utc(2026),
  sortAt: DateTime.parse(json['sortAt']! as String),
  isFavorite: json['favorite'] as bool? ?? false,
  title: json['title'] as String? ?? '',
  locationText: json['location'] as String? ?? '',
  notes: json['notes'] as String? ?? '',
);

Ingestion ingestionFrom(Map<String, Object?> json) => Ingestion(
  id: uuid(json['id']! as String),
  experienceId: uuid(json['experience']! as String),
  substanceRef: substanceRef(json['substance']! as String),
  route: IngestionRoute.parse('oral'),
  units: 'mg',
  startAt: DateTime.parse(json['startAt']! as String),
  zoneId: json['zone'] as String? ?? 'Europe/Madrid',
  isPlanned: json['planned'] as bool? ?? false,
  notes: json['notes'] as String? ?? '',
);

List<Map<String, Object?>> listOf(Object? json) =>
    (json! as List<Object?>).cast<Map<String, Object?>>();

Iterable<Map<String, Object?>> casesOf(String section) =>
    listOf((fixture[section]! as Map<String, Object?>)['cases']);

List<String> ids(Iterable<String> short) => [for (final s in short) uuid(s)];

void main() {
  group('sort', () {
    for (final entry in casesOf('sort')) {
      test('${entry['name']} (${entry['source']})', () {
        final experiences = listOf(entry['experiences']).map(experienceFrom);
        final index = JournalIndex(
          experiences: experiences,
          ingestions: const [],
        );
        expect([
          for (final e in index.entries) e.experience.id,
        ], ids((entry['expect']! as List<Object?>).cast()));
        final sorted = experiences.toList()..sort(compareJournalOrder);
        expect([
          for (final e in sorted) e.id,
        ], ids((entry['expect']! as List<Object?>).cast()));
      });
    }
  });

  group('entries', () {
    for (final entry in casesOf('entries')) {
      test('${entry['name']} (${entry['source']})', () {
        final index = JournalIndex(
          experiences: [
            experienceFrom({'id': 'e1', 'sortAt': '2026-12-05T21:00:00Z'}),
          ],
          ingestions: listOf(entry['ingestions']).map(ingestionFrom),
        );
        final card = index.entries.single;
        final expected = entry['expect']! as Map<String, Object?>;
        expect(card.substances, expected['substances']);
        expect(card.plannedOnly, Set.of(expected['plannedOnly']! as List));
        expect(card.plannedCount, expected['planned']);
        final first = expected['first'] as String?;
        expect(card.first?.id, first == null ? null : uuid(first));
        expect(
          card.ingestions.map((i) => i.experienceId),
          everyElement(uuid('e1')),
        );
      });
    }
  });

  group('search', () {
    final journal =
        (fixture['search']! as Map<String, Object?>)['journal']!
            as Map<String, Object?>;
    JournalIndex indexWith(Object? aliases) => JournalIndex(
      experiences: listOf(journal['experiences']).map(experienceFrom),
      ingestions: listOf(journal['ingestions']).map(ingestionFrom),
      customNames: {
        for (final MapEntry(:key, :value)
            in (journal['customNames']! as Map<String, Object?>).entries)
          uuid(key): value! as String,
      },
      aliases: {
        for (final MapEntry(:key, :value)
            in (aliases! as Map<String, Object?>).entries)
          key: (value! as List<Object?>).cast<String>(),
      },
    );
    for (final entry in casesOf('search')) {
      test('${entry['name']} (${entry['source']})', () {
        final index = indexWith(entry['aliases'] ?? journal['aliases']);
        expect([
          for (final e in index.search(entry['query']! as String))
            e.experience.id,
        ], ids((entry['expect']! as List<Object?>).cast()));
      });
    }
  });

  test('search terms are folded words, each once', () {
    expect(journalSearchTerms('  Café  2C-B café -- '), ['cafe', '2cb']);
    expect(journalSearchTerms(''), isEmpty);
  });

  test('a search over 2000 experiences takes a few milliseconds', () {
    final experiences = [
      for (var i = 0; i < 2000; i++)
        Experience(
          id: uuid('e$i'),
          createdAt: DateTime.utc(2026),
          sortAt: DateTime.utc(2026).add(Duration(hours: 4 * i)),
          title: 'Evening $i',
          notes: 'Notes about the evening number $i, with friends',
          locationText: 'Home',
          isFavorite: i % 50 == 0,
        ),
    ];
    final ingestions = [
      for (var i = 0; i < 6000; i++)
        Ingestion(
          id: uuid('i$i'),
          experienceId: uuid('e${i ~/ 3}'),
          substanceRef: const ['Caffeine', 'MDMA', 'Ketamine', 'Kava'][i % 4],
          route: IngestionRoute.parse('oral'),
          units: 'mg',
          startAt: DateTime.utc(2026).add(Duration(hours: 4 * (i ~/ 3))),
          zoneId: 'Europe/Madrid',
        ),
    ];
    final index = JournalIndex(
      experiences: experiences,
      ingestions: ingestions,
      aliases: const {
        'MDMA': ['Molly', 'Ecstasy'],
      },
    );
    expect(index.entries, hasLength(2000));
    ['molly', 'friends kava', 'zebra'].forEach(index.search); // warm up
    final watch = Stopwatch()..start();
    const rounds = 20;
    for (var r = 0; r < rounds; r++) {
      index
        ..search('molly')
        ..search('friends kava')
        ..search('evening 1999')
        ..search('zebra');
    }
    watch.stop();
    // A generous bound per query, far above the expected sub-millisecond
    // time, so a slow shared machine does not fail it: a key press must
    // never wait on the search (docs/SPEC.md, Non-functional requirements).
    expect(watch.elapsedMicroseconds / (rounds * 4), lessThan(16000));
    expect(index.search('evening 1999').single.experience.id, uuid('e1999'));
  });
}
