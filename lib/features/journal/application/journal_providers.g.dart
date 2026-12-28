// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'journal_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Ingestions and substance colors; logging reads the user's grouping
/// window at each log.

@ProviderFor(ingestionRepository)
final ingestionRepositoryProvider = IngestionRepositoryProvider._();

/// Ingestions and substance colors; logging reads the user's grouping
/// window at each log.

final class IngestionRepositoryProvider
    extends
        $FunctionalProvider<
          IngestionRepository,
          IngestionRepository,
          IngestionRepository
        >
    with $Provider<IngestionRepository> {
  /// Ingestions and substance colors; logging reads the user's grouping
  /// window at each log.
  IngestionRepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'ingestionRepositoryProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$ingestionRepositoryHash();

  @$internal
  @override
  $ProviderElement<IngestionRepository> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  IngestionRepository create(Ref ref) {
    return ingestionRepository(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(IngestionRepository value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<IngestionRepository>(value),
    );
  }
}

String _$ingestionRepositoryHash() =>
    r'7c05e3b563fb713a0896738a9ce9248678c5ffae';

/// Experiences, their ratings and timed notes.

@ProviderFor(experienceRepository)
final experienceRepositoryProvider = ExperienceRepositoryProvider._();

/// Experiences, their ratings and timed notes.

final class ExperienceRepositoryProvider
    extends
        $FunctionalProvider<
          ExperienceRepository,
          ExperienceRepository,
          ExperienceRepository
        >
    with $Provider<ExperienceRepository> {
  /// Experiences, their ratings and timed notes.
  ExperienceRepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'experienceRepositoryProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$experienceRepositoryHash();

  @$internal
  @override
  $ProviderElement<ExperienceRepository> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  ExperienceRepository create(Ref ref) {
    return experienceRepository(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ExperienceRepository value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ExperienceRepository>(value),
    );
  }
}

String _$experienceRepositoryHash() =>
    r'85ad831c0a374ac201f6dbe14c0d2f492bcfd8fc';

/// The deletes the experience screen can undo (UC-03).

@ProviderFor(journalUndo)
final journalUndoProvider = JournalUndoProvider._();

/// The deletes the experience screen can undo (UC-03).

final class JournalUndoProvider
    extends $FunctionalProvider<JournalUndo, JournalUndo, JournalUndo>
    with $Provider<JournalUndo> {
  /// The deletes the experience screen can undo (UC-03).
  JournalUndoProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'journalUndoProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$journalUndoHash();

  @$internal
  @override
  $ProviderElement<JournalUndo> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  JournalUndo create(Ref ref) {
    return journalUndo(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(JournalUndo value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<JournalUndo>(value),
    );
  }
}

String _$journalUndoHash() => r'690f8c891033e303cd7e6bbfa56c9dfb48f57004';

/// Custom substances and custom units.

@ProviderFor(customSubstanceRepository)
final customSubstanceRepositoryProvider = CustomSubstanceRepositoryProvider._();

/// Custom substances and custom units.

final class CustomSubstanceRepositoryProvider
    extends
        $FunctionalProvider<
          CustomSubstanceRepository,
          CustomSubstanceRepository,
          CustomSubstanceRepository
        >
    with $Provider<CustomSubstanceRepository> {
  /// Custom substances and custom units.
  CustomSubstanceRepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'customSubstanceRepositoryProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$customSubstanceRepositoryHash();

  @$internal
  @override
  $ProviderElement<CustomSubstanceRepository> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  CustomSubstanceRepository create(Ref ref) {
    return customSubstanceRepository(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(CustomSubstanceRepository value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<CustomSubstanceRepository>(value),
    );
  }
}

String _$customSubstanceRepositoryHash() =>
    r'4e9c145c95c56bd10940d6037538f08f928007da';

/// The journal list: favorites first, then newest first.

@ProviderFor(experiences)
final experiencesProvider = ExperiencesProvider._();

/// The journal list: favorites first, then newest first.

final class ExperiencesProvider
    extends
        $FunctionalProvider<
          AsyncValue<JournalRead<Experience>>,
          JournalRead<Experience>,
          Stream<JournalRead<Experience>>
        >
    with
        $FutureModifier<JournalRead<Experience>>,
        $StreamProvider<JournalRead<Experience>> {
  /// The journal list: favorites first, then newest first.
  ExperiencesProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'experiencesProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$experiencesHash();

  @$internal
  @override
  $StreamProviderElement<JournalRead<Experience>> $createElement(
    $ProviderPointer pointer,
  ) => $StreamProviderElement(pointer);

  @override
  Stream<JournalRead<Experience>> create(Ref ref) {
    return experiences(ref);
  }
}

String _$experiencesHash() => r'fa4dd14bc35418b07f00f5ff454aebc89f9ad678';

/// One experience: one item, or none once it is deleted.

@ProviderFor(experience)
final experienceProvider = ExperienceFamily._();

/// One experience: one item, or none once it is deleted.

final class ExperienceProvider
    extends
        $FunctionalProvider<
          AsyncValue<JournalRead<Experience>>,
          JournalRead<Experience>,
          Stream<JournalRead<Experience>>
        >
    with
        $FutureModifier<JournalRead<Experience>>,
        $StreamProvider<JournalRead<Experience>> {
  /// One experience: one item, or none once it is deleted.
  ExperienceProvider._({
    required ExperienceFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'experienceProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$experienceHash();

  @override
  String toString() {
    return r'experienceProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $StreamProviderElement<JournalRead<Experience>> $createElement(
    $ProviderPointer pointer,
  ) => $StreamProviderElement(pointer);

  @override
  Stream<JournalRead<Experience>> create(Ref ref) {
    final argument = this.argument as String;
    return experience(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is ExperienceProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$experienceHash() => r'5d27b238be9def79526c4a47048ce462fbb6faef';

/// One experience: one item, or none once it is deleted.

final class ExperienceFamily extends $Family
    with $FunctionalFamilyOverride<Stream<JournalRead<Experience>>, String> {
  ExperienceFamily._()
    : super(
        retry: null,
        name: r'experienceProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// One experience: one item, or none once it is deleted.

  ExperienceProvider call(String id) =>
      ExperienceProvider._(argument: id, from: this);

  @override
  String toString() => r'experienceProvider';
}

/// The ingestions of one experience, oldest first.

@ProviderFor(experienceIngestions)
final experienceIngestionsProvider = ExperienceIngestionsFamily._();

/// The ingestions of one experience, oldest first.

final class ExperienceIngestionsProvider
    extends
        $FunctionalProvider<
          AsyncValue<JournalRead<Ingestion>>,
          JournalRead<Ingestion>,
          Stream<JournalRead<Ingestion>>
        >
    with
        $FutureModifier<JournalRead<Ingestion>>,
        $StreamProvider<JournalRead<Ingestion>> {
  /// The ingestions of one experience, oldest first.
  ExperienceIngestionsProvider._({
    required ExperienceIngestionsFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'experienceIngestionsProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$experienceIngestionsHash();

  @override
  String toString() {
    return r'experienceIngestionsProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $StreamProviderElement<JournalRead<Ingestion>> $createElement(
    $ProviderPointer pointer,
  ) => $StreamProviderElement(pointer);

  @override
  Stream<JournalRead<Ingestion>> create(Ref ref) {
    final argument = this.argument as String;
    return experienceIngestions(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is ExperienceIngestionsProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$experienceIngestionsHash() =>
    r'28037077418a278418916621f0115c3305a32411';

/// The ingestions of one experience, oldest first.

final class ExperienceIngestionsFamily extends $Family
    with $FunctionalFamilyOverride<Stream<JournalRead<Ingestion>>, String> {
  ExperienceIngestionsFamily._()
    : super(
        retry: null,
        name: r'experienceIngestionsProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// The ingestions of one experience, oldest first.

  ExperienceIngestionsProvider call(String experienceId) =>
      ExperienceIngestionsProvider._(argument: experienceId, from: this);

  @override
  String toString() => r'experienceIngestionsProvider';
}

/// Every ingestion, oldest first (search, calendar, stats, tolerance).

@ProviderFor(allIngestions)
final allIngestionsProvider = AllIngestionsProvider._();

/// Every ingestion, oldest first (search, calendar, stats, tolerance).

final class AllIngestionsProvider
    extends
        $FunctionalProvider<
          AsyncValue<JournalRead<Ingestion>>,
          JournalRead<Ingestion>,
          Stream<JournalRead<Ingestion>>
        >
    with
        $FutureModifier<JournalRead<Ingestion>>,
        $StreamProvider<JournalRead<Ingestion>> {
  /// Every ingestion, oldest first (search, calendar, stats, tolerance).
  AllIngestionsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'allIngestionsProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$allIngestionsHash();

  @$internal
  @override
  $StreamProviderElement<JournalRead<Ingestion>> $createElement(
    $ProviderPointer pointer,
  ) => $StreamProviderElement(pointer);

  @override
  Stream<JournalRead<Ingestion>> create(Ref ref) {
    return allIngestions(ref);
  }
}

String _$allIngestionsHash() => r'ee43901d42646ee71785eac0e3be006ed5867456';

/// The Shulgin ratings of one experience, in time order.

@ProviderFor(experienceRatings)
final experienceRatingsProvider = ExperienceRatingsFamily._();

/// The Shulgin ratings of one experience, in time order.

final class ExperienceRatingsProvider
    extends
        $FunctionalProvider<
          AsyncValue<JournalRead<ShulginRating>>,
          JournalRead<ShulginRating>,
          Stream<JournalRead<ShulginRating>>
        >
    with
        $FutureModifier<JournalRead<ShulginRating>>,
        $StreamProvider<JournalRead<ShulginRating>> {
  /// The Shulgin ratings of one experience, in time order.
  ExperienceRatingsProvider._({
    required ExperienceRatingsFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'experienceRatingsProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$experienceRatingsHash();

  @override
  String toString() {
    return r'experienceRatingsProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $StreamProviderElement<JournalRead<ShulginRating>> $createElement(
    $ProviderPointer pointer,
  ) => $StreamProviderElement(pointer);

  @override
  Stream<JournalRead<ShulginRating>> create(Ref ref) {
    final argument = this.argument as String;
    return experienceRatings(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is ExperienceRatingsProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$experienceRatingsHash() => r'd50bd3bf7baf9e0b5930e3755cc250effa489273';

/// The Shulgin ratings of one experience, in time order.

final class ExperienceRatingsFamily extends $Family
    with $FunctionalFamilyOverride<Stream<JournalRead<ShulginRating>>, String> {
  ExperienceRatingsFamily._()
    : super(
        retry: null,
        name: r'experienceRatingsProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// The Shulgin ratings of one experience, in time order.

  ExperienceRatingsProvider call(String experienceId) =>
      ExperienceRatingsProvider._(argument: experienceId, from: this);

  @override
  String toString() => r'experienceRatingsProvider';
}

/// The timed notes of one experience, in time order.

@ProviderFor(experienceTimedNotes)
final experienceTimedNotesProvider = ExperienceTimedNotesFamily._();

/// The timed notes of one experience, in time order.

final class ExperienceTimedNotesProvider
    extends
        $FunctionalProvider<
          AsyncValue<JournalRead<TimedNote>>,
          JournalRead<TimedNote>,
          Stream<JournalRead<TimedNote>>
        >
    with
        $FutureModifier<JournalRead<TimedNote>>,
        $StreamProvider<JournalRead<TimedNote>> {
  /// The timed notes of one experience, in time order.
  ExperienceTimedNotesProvider._({
    required ExperienceTimedNotesFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'experienceTimedNotesProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$experienceTimedNotesHash();

  @override
  String toString() {
    return r'experienceTimedNotesProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $StreamProviderElement<JournalRead<TimedNote>> $createElement(
    $ProviderPointer pointer,
  ) => $StreamProviderElement(pointer);

  @override
  Stream<JournalRead<TimedNote>> create(Ref ref) {
    final argument = this.argument as String;
    return experienceTimedNotes(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is ExperienceTimedNotesProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$experienceTimedNotesHash() =>
    r'4492e48dc271658878e40fff26ba4ff3d4c29a5f';

/// The timed notes of one experience, in time order.

final class ExperienceTimedNotesFamily extends $Family
    with $FunctionalFamilyOverride<Stream<JournalRead<TimedNote>>, String> {
  ExperienceTimedNotesFamily._()
    : super(
        retry: null,
        name: r'experienceTimedNotesProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// The timed notes of one experience, in time order.

  ExperienceTimedNotesProvider call(String experienceId) =>
      ExperienceTimedNotesProvider._(argument: experienceId, from: this);

  @override
  String toString() => r'experienceTimedNotesProvider';
}

/// Every custom substance, by name.

@ProviderFor(customSubstances)
final customSubstancesProvider = CustomSubstancesProvider._();

/// Every custom substance, by name.

final class CustomSubstancesProvider
    extends
        $FunctionalProvider<
          AsyncValue<JournalRead<CustomSubstance>>,
          JournalRead<CustomSubstance>,
          Stream<JournalRead<CustomSubstance>>
        >
    with
        $FutureModifier<JournalRead<CustomSubstance>>,
        $StreamProvider<JournalRead<CustomSubstance>> {
  /// Every custom substance, by name.
  CustomSubstancesProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'customSubstancesProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$customSubstancesHash();

  @$internal
  @override
  $StreamProviderElement<JournalRead<CustomSubstance>> $createElement(
    $ProviderPointer pointer,
  ) => $StreamProviderElement(pointer);

  @override
  Stream<JournalRead<CustomSubstance>> create(Ref ref) {
    return customSubstances(ref);
  }
}

String _$customSubstancesHash() => r'8743c8571d102b2bbd790a507a28d068edf15c50';

/// How many ingestions and custom units refer to the custom substance [id].

@ProviderFor(customSubstanceUse)
final customSubstanceUseProvider = CustomSubstanceUseFamily._();

/// How many ingestions and custom units refer to the custom substance [id].

final class CustomSubstanceUseProvider
    extends
        $FunctionalProvider<
          AsyncValue<CustomSubstanceUse>,
          CustomSubstanceUse,
          Stream<CustomSubstanceUse>
        >
    with
        $FutureModifier<CustomSubstanceUse>,
        $StreamProvider<CustomSubstanceUse> {
  /// How many ingestions and custom units refer to the custom substance [id].
  CustomSubstanceUseProvider._({
    required CustomSubstanceUseFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'customSubstanceUseProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$customSubstanceUseHash();

  @override
  String toString() {
    return r'customSubstanceUseProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $StreamProviderElement<CustomSubstanceUse> $createElement(
    $ProviderPointer pointer,
  ) => $StreamProviderElement(pointer);

  @override
  Stream<CustomSubstanceUse> create(Ref ref) {
    final argument = this.argument as String;
    return customSubstanceUse(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is CustomSubstanceUseProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$customSubstanceUseHash() =>
    r'52131f610a3583db345910b1aa24d46229be1a62';

/// How many ingestions and custom units refer to the custom substance [id].

final class CustomSubstanceUseFamily extends $Family
    with $FunctionalFamilyOverride<Stream<CustomSubstanceUse>, String> {
  CustomSubstanceUseFamily._()
    : super(
        retry: null,
        name: r'customSubstanceUseProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// How many ingestions and custom units refer to the custom substance [id].

  CustomSubstanceUseProvider call(String id) =>
      CustomSubstanceUseProvider._(argument: id, from: this);

  @override
  String toString() => r'customSubstanceUseProvider';
}

/// Every custom unit, archived ones included.

@ProviderFor(customUnits)
final customUnitsProvider = CustomUnitsProvider._();

/// Every custom unit, archived ones included.

final class CustomUnitsProvider
    extends
        $FunctionalProvider<
          AsyncValue<JournalRead<CustomUnit>>,
          JournalRead<CustomUnit>,
          Stream<JournalRead<CustomUnit>>
        >
    with
        $FutureModifier<JournalRead<CustomUnit>>,
        $StreamProvider<JournalRead<CustomUnit>> {
  /// Every custom unit, archived ones included.
  CustomUnitsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'customUnitsProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$customUnitsHash();

  @$internal
  @override
  $StreamProviderElement<JournalRead<CustomUnit>> $createElement(
    $ProviderPointer pointer,
  ) => $StreamProviderElement(pointer);

  @override
  Stream<JournalRead<CustomUnit>> create(Ref ref) {
    return customUnits(ref);
  }
}

String _$customUnitsHash() => r'b757e218efc34addc74079749c109e6ea9d20826';

/// The ids of the custom units that an ingestion counts in.

@ProviderFor(usedCustomUnits)
final usedCustomUnitsProvider = UsedCustomUnitsProvider._();

/// The ids of the custom units that an ingestion counts in.

final class UsedCustomUnitsProvider
    extends
        $FunctionalProvider<
          AsyncValue<Set<String>>,
          Set<String>,
          Stream<Set<String>>
        >
    with $FutureModifier<Set<String>>, $StreamProvider<Set<String>> {
  /// The ids of the custom units that an ingestion counts in.
  UsedCustomUnitsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'usedCustomUnitsProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$usedCustomUnitsHash();

  @$internal
  @override
  $StreamProviderElement<Set<String>> $createElement(
    $ProviderPointer pointer,
  ) => $StreamProviderElement(pointer);

  @override
  Stream<Set<String>> create(Ref ref) {
    return usedCustomUnits(ref);
  }
}

String _$usedCustomUnitsHash() => r'b8d88d7c66e48205764bb7e14ccb04e2e59ebdb3';

/// The stable color of each substance, by substance reference.

@ProviderFor(substanceColors)
final substanceColorsProvider = SubstanceColorsProvider._();

/// The stable color of each substance, by substance reference.

final class SubstanceColorsProvider
    extends
        $FunctionalProvider<
          AsyncValue<Map<String, int>>,
          Map<String, int>,
          Stream<Map<String, int>>
        >
    with $FutureModifier<Map<String, int>>, $StreamProvider<Map<String, int>> {
  /// The stable color of each substance, by substance reference.
  SubstanceColorsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'substanceColorsProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$substanceColorsHash();

  @$internal
  @override
  $StreamProviderElement<Map<String, int>> $createElement(
    $ProviderPointer pointer,
  ) => $StreamProviderElement(pointer);

  @override
  Stream<Map<String, int>> create(Ref ref) {
    return substanceColors(ref);
  }
}

String _$substanceColorsHash() => r'7aabfe4a3d16f077d07ac4478a0fe77cfa30773a';

/// The companions, one spelling per person, blank names left out
/// (docs/adr/0038-consumer-names.md).

@ProviderFor(companionNames)
final companionNamesProvider = CompanionNamesProvider._();

/// The companions, one spelling per person, blank names left out
/// (docs/adr/0038-consumer-names.md).

final class CompanionNamesProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<String>>,
          List<String>,
          Stream<List<String>>
        >
    with $FutureModifier<List<String>>, $StreamProvider<List<String>> {
  /// The companions, one spelling per person, blank names left out
  /// (docs/adr/0038-consumer-names.md).
  CompanionNamesProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'companionNamesProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$companionNamesHash();

  @$internal
  @override
  $StreamProviderElement<List<String>> $createElement(
    $ProviderPointer pointer,
  ) => $StreamProviderElement(pointer);

  @override
  Stream<List<String>> create(Ref ref) {
    return companionNames(ref);
  }
}

String _$companionNamesHash() => r'7b2928e6eefbaa5ea292947bcc91c73ea1c65877';
