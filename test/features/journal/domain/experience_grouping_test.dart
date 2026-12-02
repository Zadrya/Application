// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/features/journal/domain/experience_grouping.dart';

import 'fixture_ingestions.dart';

final Map<String, Object?> fixture = journalFixture('experience_grouping.json');
final Map<String, Object?> defaults =
    fixture['defaults']! as Map<String, Object?>;

void main() {
  group('assignExperience', () {
    for (final entry in casesOf(fixture, 'assignment')) {
      test('${entry['name']} (${entry['source']})', () {
        final existing = [
          for (final raw in entry['existing']! as List<Object?>)
            ingestionFrom(defaults, raw! as Map<String, Object?>),
        ];
        final added = entry['new']! as Map<String, Object?>;
        final end = added['endAt'] as String?;
        final hours = entry['windowHours'] as int? ?? 12;
        final override = switch (entry['override'] as String?) {
          null => null,
          'new' => const ForceNewExperience(),
          final id => ChooseExperience(uuid(id)),
        };
        ExperienceAssignment assign() => assignExperience(
          startAt: DateTime.parse(added['startAt']! as String),
          endAt: end == null ? null : DateTime.parse(end),
          existing: existing,
          window: Duration(hours: hours),
          override: override,
        );
        switch (entry['expect']! as String) {
          case 'invalid':
            expect(assign, throwsArgumentError);
          case 'new':
            expect(assign(), const NewExperience());
          case final id:
            expect(assign(), ExistingExperience(uuid(id)));
        }
      });
    }

    test('the default window is 12 h (docs/SPEC.md, Confirmed defaults)', () {
      expect(defaultGroupingWindow, const Duration(hours: 12));
    });

    test('refuses instants that are not UTC', () {
      expect(
        () => assignExperience(startAt: DateTime(2026, 11, 29), existing: []),
        throwsArgumentError,
      );
      expect(
        () => assignExperience(
          startAt: DateTime.utc(2026, 11, 29),
          endAt: DateTime(2026, 11, 30),
          existing: [],
        ),
        throwsArgumentError,
      );
    });

    test('refuses to choose an experience that is not a UUIDv7', () {
      expect(() => ChooseExperience('e1'), throwsArgumentError);
    });

    test('assignments are values', () {
      expect(
        ExistingExperience(uuid('e1')).hashCode,
        ExistingExperience(uuid('e1')).hashCode,
      );
      expect(
        ExistingExperience(uuid('e1')),
        isNot(ExistingExperience(uuid('e2'))),
      );
      expect(const NewExperience().hashCode, const NewExperience().hashCode);
      expect(const NewExperience(), isNot(ExistingExperience(uuid('e1'))));
      expect('${ExistingExperience(uuid('e1'))}', contains(uuid('e1')));
      expect('${const NewExperience()}', 'NewExperience()');
    });
  });

  group('reassignExperience', () {
    for (final entry in casesOf(fixture, 'reassignment')) {
      test('${entry['name']} (${entry['source']})', () {
        final existing = [
          for (final raw in entry['existing']! as List<Object?>)
            ingestionFrom(defaults, raw! as Map<String, Object?>),
        ];
        final override = switch (entry['override'] as String?) {
          null => null,
          'new' => const ForceNewExperience(),
          final id => ChooseExperience(uuid(id)),
        };
        final expected = entry['expect']! as String;
        final emptied = entry['emptied'] as String?;
        expect(
          reassignExperience(
            edited: ingestionFrom(
              defaults,
              entry['edited']! as Map<String, Object?>,
            ),
            existing: existing,
            override: override,
          ),
          Reassignment(
            expected == 'new'
                ? const NewExperience()
                : ExistingExperience(uuid(expected)),
            emptiedExperienceId: emptied == null ? null : uuid(emptied),
          ),
        );
      });
    }

    test('results are values', () {
      final moved = Reassignment(
        const NewExperience(),
        emptiedExperienceId: uuid('e1'),
      );
      expect(
        moved.hashCode,
        Reassignment(
          const NewExperience(),
          emptiedExperienceId: uuid('e1'),
        ).hashCode,
      );
      expect(moved, isNot(const Reassignment(NewExperience())));
      expect('$moved', contains(uuid('e1')));
    });
  });

  group('experienceSortAt', () {
    for (final entry in casesOf(fixture, 'sortTime')) {
      test('${entry['name']} (${entry['source']})', () {
        final ingestions = [
          for (final (index, raw)
              in (entry['ingestions']! as List<Object?>).indexed)
            ingestionFrom(
              defaults,
              raw! as Map<String, Object?>,
              id: 'i${index + 1}',
            ),
        ];
        final expected = entry['expect'] as String?;
        expect(
          experienceSortAt(ingestions),
          expected == null ? isNull : DateTime.parse(expected),
        );
      });
    }
  });
}
