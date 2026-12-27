// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:zadrya/features/dataset/domain/models/substance_dataset.dart';
import 'package:zadrya/features/dataset/domain/semantic_version.dart';
import 'package:zadrya/features/journal/application/journal_providers.dart';
import 'package:zadrya/features/journal/domain/models/custom_substance.dart';

/// A small dataset for the substance screens' widget and golden tests, so
/// that they do not change when the bundled dataset is updated. It covers
/// every state the page draws: full doses and durations (MDMA, oral), a
/// route with a missing dose boundary and no durations (MDMA, insufflated),
/// an approximate curve and no interaction data (Ayahuasca), a substance
/// without routes (Ketamine), and a dangerous group, a dangerous name and an
/// uncertain name.
final SubstanceDataset screenDataset = screenDatasetWith();

/// [screenDataset], with [maoiMembers] as the members of the MAOIs group.
SubstanceDataset screenDatasetWith({
  List<String> maoiMembers = const ['Ayahuasca'],
}) => SubstanceDataset(
  schemaVersion: SemanticVersion.parse('1.0.0'),
  datasetVersion: SemanticVersion.parse('1.2.0'),
  attribution: const [
    Attribution(
      name: 'PsychonautWiki contributors (text)',
      url: 'https://psychonautwiki.org/wiki/Copyrights',
      license: 'CC-BY-SA-4.0',
    ),
  ],
  categories: const [],
  interactionGroups: [
    SubstanceGroup(id: 'maois', name: 'MAOIs', members: maoiMembers),
  ],
  crossToleranceGroups: const [
    SubstanceGroup(
      id: 'serotonergic',
      name: 'Serotonergic',
      members: ['MDMA', 'Ayahuasca'],
    ),
  ],
  substances: [
    _substance(
      'MDMA',
      aliases: const ['Molly'],
      psychoactive: const ['Entactogen', 'Stimulants'],
      chemical: const ['Substituted amphetamines'],
      summary: 'An entactogen that increases the release of serotonin.',
      roas: const [
        Roa(
          route: AdministrationRoute.oral,
          dose: Dose(
            units: 'mg',
            thresholdMin: 20,
            lightMin: 40,
            commonMin: 75,
            strongMin: 140,
            heavyMin: 180,
          ),
          duration: PhaseDurations(
            onset: DurationRange(min: 20, max: 60),
            comeup: DurationRange(min: 15, max: 30),
            peak: DurationRange(min: 90, max: 150),
            offset: DurationRange(min: 60, max: 120),
            total: DurationRange(min: 180, max: 360),
          ),
        ),
        Roa(
          route: AdministrationRoute.insufflated,
          dose: Dose(units: 'mg', thresholdMin: 10, commonMin: 30.5),
        ),
      ],
      tolerance: const Tolerance(
        full: 'with prolonged and repeated use',
        half: ToleranceTime(text: '1 month', min: 43200, max: 43200),
        zero: ToleranceTime(text: '2 months', min: 86400, max: 86400),
      ),
      crossTolerances: const ['serotonergic'],
      interactions: const Interactions(
        dangerous: [GroupTarget('maois'), SubstanceTarget('Tramadol')],
        unsafe: [],
        uncertain: [SubstanceTarget('Caffeine')],
      ),
      saferUse: const ['Drink water in moderation.', 'Rest between doses.'],
    ),
    _substance(
      'Ayahuasca',
      aliases: const ['Yagé'],
      psychoactive: const ['Psychedelic'],
      roas: const [
        Roa(
          route: AdministrationRoute.oral,
          duration: PhaseDurations(
            onset: DurationRange(min: 20, max: 40),
            total: DurationRange(min: 240, max: 360),
          ),
        ),
      ],
      crossTolerances: const ['serotonergic'],
    ),
    _substance(
      'Caffeine',
      psychoactive: const ['Stimulants'],
      interactions: const Interactions(
        dangerous: [],
        unsafe: [],
        uncertain: [SubstanceTarget('MDMA')],
      ),
    ),
    _substance(
      'Tramadol',
      psychoactive: const ['Opioids'],
      interactions: const Interactions(
        dangerous: [SubstanceTarget('MDMA')],
        unsafe: [],
        uncertain: [],
      ),
    ),
    _substance('Ketamine', psychoactive: const ['Dissociatives']),
  ],
);

Substance _substance(
  String name, {
  List<String> aliases = const [],
  List<String> psychoactive = const [],
  List<String> chemical = const [],
  String? summary,
  List<Roa> roas = const [],
  Tolerance? tolerance,
  List<String> crossTolerances = const [],
  Interactions interactions = const Interactions(
    dangerous: [],
    unsafe: [],
    uncertain: [],
  ),
  List<String>? saferUse,
}) => Substance(
  name: name,
  aliases: aliases,
  url: 'https://psychonautwiki.org/wiki/$name',
  summary: summary,
  categories: const [],
  classes: SubstanceClasses(psychoactive: psychoactive, chemical: chemical),
  roas: roas,
  tolerance: tolerance,
  crossTolerances: crossTolerances,
  interactions: interactions,
  toxicities: const [],
  saferUse: saferUse,
);

/// The user's own substances, for screen tests without a database.
Override ownSubstances(List<CustomSubstance> items) =>
    customSubstancesProvider.overrideWithValue(AsyncData(JournalRead(items)));
