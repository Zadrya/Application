// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'surface_content_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// What the surfaces outside the app show, computed again when the journal,
/// the dataset or a setting it reads changes
/// (docs/adr/0053-content-of-surfaces-outside-the-app.md).
///
/// Null while something it needs has not been read: at the start, and for a
/// moment when a dose begins a new experience or the dataset changes. That is
/// not [NothingActive]: a new value follows, and whoever writes the content
/// keeps the last one until then. If names were hidden meanwhile, a content
/// with a name is replaced at once by the one without, its end rounded up as
/// the ADR says.
///
/// It reads the doses that can still be active and the whole of their
/// experiences, never the whole journal.
///
/// It does not follow the clock: the content stays true as time passes, and
/// whoever writes it invalidates this provider when the app comes back and
/// when the content ends, to show another experience that is still active.
///
/// A journal that cannot be read gives [NothingActive], so that no name
/// stays on show on the word of an old read. Without custom substances a
/// custom name is hidden, without the dataset no duration is known, and
/// without the setting the window is the default.

@ProviderFor(surfaceContent)
final surfaceContentProvider = SurfaceContentProvider._();

/// What the surfaces outside the app show, computed again when the journal,
/// the dataset or a setting it reads changes
/// (docs/adr/0053-content-of-surfaces-outside-the-app.md).
///
/// Null while something it needs has not been read: at the start, and for a
/// moment when a dose begins a new experience or the dataset changes. That is
/// not [NothingActive]: a new value follows, and whoever writes the content
/// keeps the last one until then. If names were hidden meanwhile, a content
/// with a name is replaced at once by the one without, its end rounded up as
/// the ADR says.
///
/// It reads the doses that can still be active and the whole of their
/// experiences, never the whole journal.
///
/// It does not follow the clock: the content stays true as time passes, and
/// whoever writes it invalidates this provider when the app comes back and
/// when the content ends, to show another experience that is still active.
///
/// A journal that cannot be read gives [NothingActive], so that no name
/// stays on show on the word of an old read. Without custom substances a
/// custom name is hidden, without the dataset no duration is known, and
/// without the setting the window is the default.

final class SurfaceContentProvider
    extends
        $FunctionalProvider<SurfaceContent?, SurfaceContent?, SurfaceContent?>
    with $Provider<SurfaceContent?> {
  /// What the surfaces outside the app show, computed again when the journal,
  /// the dataset or a setting it reads changes
  /// (docs/adr/0053-content-of-surfaces-outside-the-app.md).
  ///
  /// Null while something it needs has not been read: at the start, and for a
  /// moment when a dose begins a new experience or the dataset changes. That is
  /// not [NothingActive]: a new value follows, and whoever writes the content
  /// keeps the last one until then. If names were hidden meanwhile, a content
  /// with a name is replaced at once by the one without, its end rounded up as
  /// the ADR says.
  ///
  /// It reads the doses that can still be active and the whole of their
  /// experiences, never the whole journal.
  ///
  /// It does not follow the clock: the content stays true as time passes, and
  /// whoever writes it invalidates this provider when the app comes back and
  /// when the content ends, to show another experience that is still active.
  ///
  /// A journal that cannot be read gives [NothingActive], so that no name
  /// stays on show on the word of an old read. Without custom substances a
  /// custom name is hidden, without the dataset no duration is known, and
  /// without the setting the window is the default.
  SurfaceContentProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'surfaceContentProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$surfaceContentHash();

  @$internal
  @override
  $ProviderElement<SurfaceContent?> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  SurfaceContent? create(Ref ref) {
    return surfaceContent(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(SurfaceContent? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<SurfaceContent?>(value),
    );
  }
}

String _$surfaceContentHash() => r'b5eb44f78ee5a797b5ee9de0572d569704f4cc37';

/// The ingestions taken at [from] or later, without an end, so that a dose
/// logged later is in it.

@ProviderFor(surfaceDoses)
final surfaceDosesProvider = SurfaceDosesFamily._();

/// The ingestions taken at [from] or later, without an end, so that a dose
/// logged later is in it.

final class SurfaceDosesProvider
    extends
        $FunctionalProvider<
          AsyncValue<JournalRead<Ingestion>>,
          JournalRead<Ingestion>,
          Stream<JournalRead<Ingestion>>
        >
    with
        $FutureModifier<JournalRead<Ingestion>>,
        $StreamProvider<JournalRead<Ingestion>> {
  /// The ingestions taken at [from] or later, without an end, so that a dose
  /// logged later is in it.
  SurfaceDosesProvider._({
    required SurfaceDosesFamily super.from,
    required DateTime super.argument,
  }) : super(
         retry: null,
         name: r'surfaceDosesProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$surfaceDosesHash();

  @override
  String toString() {
    return r'surfaceDosesProvider'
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
    final argument = this.argument as DateTime;
    return surfaceDoses(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is SurfaceDosesProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$surfaceDosesHash() => r'd63b6fe421adde1c889690a94ecafebe5cd9e862';

/// The ingestions taken at [from] or later, without an end, so that a dose
/// logged later is in it.

final class SurfaceDosesFamily extends $Family
    with $FunctionalFamilyOverride<Stream<JournalRead<Ingestion>>, DateTime> {
  SurfaceDosesFamily._()
    : super(
        retry: null,
        name: r'surfaceDosesProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// The ingestions taken at [from] or later, without an end, so that a dose
  /// logged later is in it.

  SurfaceDosesProvider call(DateTime from) =>
      SurfaceDosesProvider._(argument: from, from: this);

  @override
  String toString() => r'surfaceDosesProvider';
}
