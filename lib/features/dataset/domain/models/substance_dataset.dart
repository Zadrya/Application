// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:meta/meta.dart';
import 'package:zadrya/features/dataset/domain/models/attribution.dart';
import 'package:zadrya/features/dataset/domain/models/json_reading.dart';
import 'package:zadrya/features/dataset/domain/semantic_version.dart';

export 'package:zadrya/features/dataset/domain/models/attribution.dart';

/// The substance catalog, `substances.json` (`substances.schema.json` 1.x).
///
/// Written by hand to match the vendored schema: no maintained JSON Schema
/// to Dart generator works offline without telemetry
/// (docs/adr/0011-dataset-loading.md). Read a document only after it has
/// passed the schema; `test/features/dataset/domain/models_test.dart` checks
/// that every bundled dataset reads and writes back to the same JSON.
///
/// Every list is unmodifiable. Numbers keep the int or double they had.
@immutable
final class SubstanceDataset {
  /// Creates a dataset.
  const new({
    required this.schemaVersion,
    required this.datasetVersion,
    required this.attribution,
    required this.categories,
    required this.interactionGroups,
    required this.crossToleranceGroups,
    required this.substances,
  });

  /// Reads a dataset from its JSON object.
  factory fromJson(Object? json) {
    final map = objectOf(json, 'the dataset');
    return SubstanceDataset(
      schemaVersion: SemanticVersion.parse(
        requiredString(map, 'schemaVersion'),
      ),
      datasetVersion: SemanticVersion.parse(
        requiredString(map, 'datasetVersion'),
      ),
      attribution: requiredList(map, 'attribution', Attribution.fromJson),
      categories: requiredList(map, 'categories', Category.fromJson),
      interactionGroups: requiredList(
        map,
        'interactionGroups',
        SubstanceGroup.fromJson,
      ),
      crossToleranceGroups: requiredList(
        map,
        'crossToleranceGroups',
        SubstanceGroup.fromJson,
      ),
      substances: requiredList(map, 'substances', Substance.fromJson),
    );
  }

  /// Version of the schema the document follows.
  final SemanticVersion schemaVersion;

  /// Version of the dataset content.
  final SemanticVersion datasetVersion;

  /// Sources the dataset is derived from, with their licenses.
  final List<Attribution> attribution;

  /// Categories that substances refer to by id.
  final List<Category> categories;

  /// Groups that interaction targets of kind group refer to by id.
  final List<SubstanceGroup> interactionGroups;

  /// Groups that cross tolerances refer to by id.
  final List<SubstanceGroup> crossToleranceGroups;

  /// The substances.
  final List<Substance> substances;

  /// The JSON object of this dataset.
  Map<String, Object?> toJson() => {
    'schemaVersion': '$schemaVersion',
    'datasetVersion': '$datasetVersion',
    'attribution': [for (final a in attribution) a.toJson()],
    'categories': [for (final c in categories) c.toJson()],
    'interactionGroups': [for (final g in interactionGroups) g.toJson()],
    'crossToleranceGroups': [for (final g in crossToleranceGroups) g.toJson()],
    'substances': [for (final s in substances) s.toJson()],
  };
}

/// A category of substances.
@immutable
final class Category {
  /// Creates a category.
  const new({required this.id, required this.name, required this.description});

  /// Reads a category from its JSON object.
  factory fromJson(Object? json) {
    final map = objectOf(json, 'a category');
    return Category(
      id: requiredString(map, 'id'),
      name: requiredString(map, 'name'),
      description: requiredString(map, 'description'),
    );
  }

  /// Stable identifier that substances refer to.
  final String id;

  /// Display name.
  final String name;

  /// Short explanation.
  final String description;

  /// The JSON object of this category.
  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'description': description,
  };
}

/// A named group of substances, for interactions or cross tolerance.
@immutable
final class SubstanceGroup {
  /// Creates a group.
  const new({required this.id, required this.name, required this.members});

  /// Reads a group from its JSON object.
  factory fromJson(Object? json) {
    final map = objectOf(json, 'a group');
    return SubstanceGroup(
      id: requiredString(map, 'id'),
      name: requiredString(map, 'name'),
      members: requiredList(map, 'members', stringItem),
    );
  }

  /// Stable identifier that references use.
  final String id;

  /// Display name.
  final String name;

  /// Names of the member substances.
  final List<String> members;

  /// The JSON object of this group.
  Map<String, Object?> toJson() => {'id': id, 'name': name, 'members': members};
}

/// One substance.
@immutable
final class Substance {
  /// Creates a substance.
  const new({
    required this.name,
    required this.aliases,
    required this.url,
    required this.categories,
    required this.classes,
    required this.roas,
    required this.crossTolerances,
    required this.interactions,
    required this.toxicities,
    this.summary,
    this.tolerance,
    this.addictionPotential,
    this.effectsSummary,
    this.dosageRemark,
    this.generalRisks,
    this.longtermRisks,
    this.saferUse,
  });

  /// Reads a substance from its JSON object.
  factory fromJson(Object? json) {
    final map = objectOf(json, 'a substance');
    return Substance(
      name: requiredString(map, 'name'),
      aliases: requiredList(map, 'aliases', stringItem),
      url: requiredString(map, 'url'),
      summary: optionalString(map, 'summary'),
      categories: requiredList(map, 'categories', stringItem),
      classes: SubstanceClasses.fromJson(map['classes']),
      roas: requiredList(map, 'roas', Roa.fromJson),
      tolerance: optionalObject(map, 'tolerance', Tolerance.fromJson),
      crossTolerances: requiredList(map, 'crossTolerances', stringItem),
      interactions: Interactions.fromJson(map['interactions']),
      addictionPotential: optionalString(map, 'addictionPotential'),
      toxicities: requiredList(map, 'toxicities', stringItem),
      effectsSummary: optionalString(map, 'effectsSummary'),
      dosageRemark: optionalString(map, 'dosageRemark'),
      generalRisks: optionalString(map, 'generalRisks'),
      longtermRisks: optionalString(map, 'longtermRisks'),
      saferUse: optionalList(map, 'saferUse', stringItem),
    );
  }

  /// Canonical name, which ingestions store.
  final String name;

  /// Other names.
  final List<String> aliases;

  /// The PsychonautWiki page.
  final String url;

  /// One-line summary.
  final String? summary;

  /// Ids of the categories.
  final List<String> categories;

  /// Psychoactive and chemical classes.
  final SubstanceClasses classes;

  /// Routes of administration with doses, durations and bioavailability.
  final List<Roa> roas;

  /// Tolerance timeline.
  final Tolerance? tolerance;

  /// Ids of the cross tolerance groups.
  final List<String> crossTolerances;

  /// Interactions by severity.
  final Interactions interactions;

  /// Addiction potential, as text.
  final String? addictionPotential;

  /// Toxicity notes.
  final List<String> toxicities;

  /// Effects, as paragraphs.
  final String? effectsSummary;

  /// Remark about dosage, as paragraphs.
  final String? dosageRemark;

  /// General risks, as paragraphs.
  final String? generalRisks;

  /// Long-term risks, as paragraphs.
  final String? longtermRisks;

  /// Safer use advice, never empty when present.
  final List<String>? saferUse;

  /// The JSON object of this substance.
  Map<String, Object?> toJson() {
    final json = <String, Object?>{
      'name': name,
      'aliases': aliases,
      'url': url,
      'categories': categories,
      'classes': classes.toJson(),
      'roas': [for (final roa in roas) roa.toJson()],
      'crossTolerances': crossTolerances,
      'interactions': interactions.toJson(),
      'toxicities': toxicities,
    };
    putIfPresent(json, 'summary', summary);
    putIfPresent(json, 'tolerance', tolerance?.toJson());
    putIfPresent(json, 'addictionPotential', addictionPotential);
    putIfPresent(json, 'effectsSummary', effectsSummary);
    putIfPresent(json, 'dosageRemark', dosageRemark);
    putIfPresent(json, 'generalRisks', generalRisks);
    putIfPresent(json, 'longtermRisks', longtermRisks);
    putIfPresent(json, 'saferUse', saferUse);
    return json;
  }
}

/// The classes of a substance.
@immutable
final class SubstanceClasses {
  /// Creates the classes.
  const new({required this.psychoactive, required this.chemical});

  /// Reads the classes from their JSON object.
  factory fromJson(Object? json) {
    final map = objectOf(json, '"classes"');
    return SubstanceClasses(
      psychoactive: requiredList(map, 'psychoactive', stringItem),
      chemical: requiredList(map, 'chemical', stringItem),
    );
  }

  /// Psychoactive classes.
  final List<String> psychoactive;

  /// Chemical classes.
  final List<String> chemical;

  /// The JSON object of these classes.
  Map<String, Object?> toJson() => {
    'psychoactive': psychoactive,
    'chemical': chemical,
  };
}

/// The tolerance timeline of a substance; at least one field is present.
@immutable
final class Tolerance {
  /// Creates a tolerance.
  const new({this.full, this.half, this.zero});

  /// Reads a tolerance from its JSON object.
  factory fromJson(Map<String, Object?> json) => Tolerance(
    full: optionalString(json, 'full'),
    half: optionalObject(json, 'half', ToleranceTime.fromJson),
    zero: optionalObject(json, 'zero', ToleranceTime.fromJson),
  );

  /// When full tolerance is reached, as the wiki words it.
  final String? full;

  /// When tolerance is back to half.
  final ToleranceTime? half;

  /// When tolerance is back to zero.
  final ToleranceTime? zero;

  /// The JSON object of this tolerance.
  Map<String, Object?> toJson() {
    final json = <String, Object?>{};
    putIfPresent(json, 'full', full);
    putIfPresent(json, 'half', half?.toJson());
    putIfPresent(json, 'zero', zero?.toJson());
    return json;
  }
}

/// A time of the tolerance timeline: the wiki's words and, when they read
/// as a time, a range in minutes. The app uses the numbers, never the text.
@immutable
final class ToleranceTime {
  /// Creates a tolerance time; [min] and [max] are both set or both null.
  const new({required this.text, this.min, this.max});

  /// Reads a tolerance time from its JSON object.
  factory fromJson(Map<String, Object?> json) => ToleranceTime(
    text: requiredString(json, 'text'),
    min: optionalNumber(json, 'min'),
    max: optionalNumber(json, 'max'),
  );

  /// The wording of the wiki.
  final String text;

  /// Lower bound in minutes.
  final num? min;

  /// Upper bound in minutes.
  final num? max;

  /// The JSON object of this time.
  Map<String, Object?> toJson() {
    final json = <String, Object?>{'text': text};
    putIfPresent(json, 'min', min);
    putIfPresent(json, 'max', max);
    return json;
  }
}

/// The interactions of a substance, by severity.
@immutable
final class Interactions {
  /// Creates the interactions.
  const new({
    required this.dangerous,
    required this.unsafe,
    required this.uncertain,
  });

  /// Reads the interactions from their JSON object.
  factory fromJson(Object? json) {
    final map = objectOf(json, '"interactions"');
    return Interactions(
      dangerous: requiredList(map, 'dangerous', InteractionTarget.fromJson),
      unsafe: requiredList(map, 'unsafe', InteractionTarget.fromJson),
      uncertain: requiredList(map, 'uncertain', InteractionTarget.fromJson),
    );
  }

  /// Dangerous combinations.
  final List<InteractionTarget> dangerous;

  /// Unsafe combinations.
  final List<InteractionTarget> unsafe;

  /// Combinations with uncertain effects.
  final List<InteractionTarget> uncertain;

  /// The JSON object of these interactions.
  Map<String, Object?> toJson() => {
    'dangerous': [for (final t in dangerous) t.toJson()],
    'unsafe': [for (final t in unsafe) t.toJson()],
    'uncertain': [for (final t in uncertain) t.toJson()],
  };
}

/// What a substance interacts with.
@immutable
sealed class InteractionTarget {
  const new();

  /// Reads a target from its JSON object, by its `kind`.
  factory fromJson(Object? json) {
    final map = objectOf(json, 'an interaction target');
    return switch (map['kind']) {
      'substance' => SubstanceTarget(requiredString(map, 'name')),
      'group' => GroupTarget(requiredString(map, 'groupId')),
      'other' => OtherTarget(requiredString(map, 'name')),
      final kind => throw FormatException('unknown interaction kind $kind'),
    };
  }

  /// The JSON object of this target.
  Map<String, Object?> toJson();
}

/// Another substance of the dataset, by name.
final class SubstanceTarget extends InteractionTarget {
  /// Creates the target.
  const new(this.name);

  /// The substance name.
  final String name;

  @override
  Map<String, Object?> toJson() => {'kind': 'substance', 'name': name};
}

/// An interaction group, by id.
final class GroupTarget extends InteractionTarget {
  /// Creates the target.
  const new(this.groupId);

  /// Id of an interaction group.
  final String groupId;

  @override
  Map<String, Object?> toJson() => {'kind': 'group', 'groupId': groupId};
}

/// Something that is not a substance of the dataset, such as a medication.
final class OtherTarget extends InteractionTarget {
  /// Creates the target.
  const new(this.name);

  /// What it is.
  final String name;

  @override
  Map<String, Object?> toJson() => {'kind': 'other', 'name': name};
}

/// A route of administration.
enum AdministrationRoute {
  /// Swallowed.
  oral,

  /// Under the tongue.
  sublingual,

  /// Between gum and cheek.
  buccal,

  /// Snorted.
  insufflated,

  /// Rectal.
  rectal,

  /// Through the skin.
  transdermal,

  /// Under the skin.
  subcutaneous,

  /// Into a muscle.
  intramuscular,

  /// Into a vein.
  intravenous,

  /// Smoked.
  smoked,

  /// Inhaled as a vapor or gas.
  inhaled;

  /// The route of its JSON name, which is the enum name.
  static AdministrationRoute fromJson(String name) => values.firstWhere(
    (route) => route.name == name,
    orElse: () => throw FormatException('unknown route $name'),
  );
}

/// One route of a substance, with what is known about it.
@immutable
final class Roa {
  /// Creates a route entry.
  const new({
    required this.route,
    this.dose,
    this.duration,
    this.bioavailability,
  });

  /// Reads a route entry from its JSON object.
  factory fromJson(Object? json) {
    final map = objectOf(json, 'a route');
    return Roa(
      route: AdministrationRoute.fromJson(requiredString(map, 'route')),
      dose: optionalObject(map, 'dose', Dose.fromJson),
      duration: optionalObject(map, 'duration', PhaseDurations.fromJson),
      bioavailability: optionalObject(
        map,
        'bioavailability',
        Bioavailability.fromJson,
      ),
    );
  }

  /// The route.
  final AdministrationRoute route;

  /// Dose boundaries.
  final Dose? dose;

  /// Duration per phase.
  final PhaseDurations? duration;

  /// Bioavailability in percent.
  final Bioavailability? bioavailability;

  /// The JSON object of this route entry.
  Map<String, Object?> toJson() {
    final json = <String, Object?>{'route': route.name};
    putIfPresent(json, 'dose', dose?.toJson());
    putIfPresent(json, 'duration', duration?.toJson());
    putIfPresent(json, 'bioavailability', bioavailability?.toJson());
    return json;
  }
}

/// Dose boundaries for one route, in [units]: below [thresholdMin] the dose
/// is below threshold, then threshold, light, common, strong and, from
/// [heavyMin], heavy (docs/adr/0016-dose-classification-and-units.md).
@immutable
final class Dose {
  /// Creates the boundaries.
  const new({
    required this.units,
    this.thresholdMin,
    this.lightMin,
    this.commonMin,
    this.strongMin,
    this.heavyMin,
  });

  /// Reads the boundaries from their JSON object.
  factory fromJson(Map<String, Object?> json) => Dose(
    units: requiredString(json, 'units'),
    thresholdMin: optionalNumber(json, 'thresholdMin'),
    lightMin: optionalNumber(json, 'lightMin'),
    commonMin: optionalNumber(json, 'commonMin'),
    strongMin: optionalNumber(json, 'strongMin'),
    heavyMin: optionalNumber(json, 'heavyMin'),
  );

  /// Units: µg, mg and g convert, anything else is opaque.
  final String units;

  /// Lowest threshold dose.
  final num? thresholdMin;

  /// Lowest light dose.
  final num? lightMin;

  /// Lowest common dose.
  final num? commonMin;

  /// Lowest strong dose.
  final num? strongMin;

  /// Lowest heavy dose.
  final num? heavyMin;

  /// The JSON object of these boundaries.
  Map<String, Object?> toJson() {
    final json = <String, Object?>{'units': units};
    putIfPresent(json, 'thresholdMin', thresholdMin);
    putIfPresent(json, 'lightMin', lightMin);
    putIfPresent(json, 'commonMin', commonMin);
    putIfPresent(json, 'strongMin', strongMin);
    putIfPresent(json, 'heavyMin', heavyMin);
    return json;
  }
}

/// The duration of each phase, in minutes; at least one is present.
@immutable
final class PhaseDurations {
  /// Creates the durations.
  const new({
    this.onset,
    this.comeup,
    this.peak,
    this.offset,
    this.total,
    this.afterglow,
  });

  /// Reads the durations from their JSON object.
  factory fromJson(Map<String, Object?> json) => PhaseDurations(
    onset: optionalObject(json, 'onset', DurationRange.fromJson),
    comeup: optionalObject(json, 'comeup', DurationRange.fromJson),
    peak: optionalObject(json, 'peak', DurationRange.fromJson),
    offset: optionalObject(json, 'offset', DurationRange.fromJson),
    total: optionalObject(json, 'total', DurationRange.fromJson),
    afterglow: optionalObject(json, 'afterglow', DurationRange.fromJson),
  );

  /// Onset.
  final DurationRange? onset;

  /// Come-up.
  final DurationRange? comeup;

  /// Peak.
  final DurationRange? peak;

  /// Offset.
  final DurationRange? offset;

  /// Total.
  final DurationRange? total;

  /// Afterglow.
  final DurationRange? afterglow;

  /// The JSON object of these durations.
  Map<String, Object?> toJson() {
    final json = <String, Object?>{};
    putIfPresent(json, 'onset', onset?.toJson());
    putIfPresent(json, 'comeup', comeup?.toJson());
    putIfPresent(json, 'peak', peak?.toJson());
    putIfPresent(json, 'offset', offset?.toJson());
    putIfPresent(json, 'total', total?.toJson());
    putIfPresent(json, 'afterglow', afterglow?.toJson());
    return json;
  }
}

/// A range in minutes; each bound optional, at least one present.
@immutable
final class DurationRange {
  /// Creates the range.
  const new({this.min, this.max});

  /// Reads the range from its JSON object.
  factory fromJson(Map<String, Object?> json) => DurationRange(
    min: optionalNumber(json, 'min'),
    max: optionalNumber(json, 'max'),
  );

  /// Lower bound in minutes.
  final num? min;

  /// Upper bound in minutes.
  final num? max;

  /// The JSON object of this range.
  Map<String, Object?> toJson() {
    final json = <String, Object?>{};
    putIfPresent(json, 'min', min);
    putIfPresent(json, 'max', max);
    return json;
  }
}

/// Bioavailability in percent; each bound optional, at least one present.
@immutable
final class Bioavailability {
  /// Creates the range.
  const new({this.min, this.max});

  /// Reads the range from its JSON object.
  factory fromJson(Map<String, Object?> json) => Bioavailability(
    min: optionalNumber(json, 'min'),
    max: optionalNumber(json, 'max'),
  );

  /// Lower bound in percent.
  final num? min;

  /// Upper bound in percent.
  final num? max;

  /// The JSON object of this range.
  Map<String, Object?> toJson() {
    final json = <String, Object?>{};
    putIfPresent(json, 'min', min);
    putIfPresent(json, 'max', max);
    return json;
  }
}
