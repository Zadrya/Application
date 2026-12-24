// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'surface_content_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The app's [SurfaceRunner]: another isolate, since the curve of an
/// experience with many time ranges takes many frames
/// (docs/adr/0053-content-of-surfaces-outside-the-app.md, Providing it); tests
/// override it.

@ProviderFor(surfaceRunner)
final surfaceRunnerProvider = SurfaceRunnerProvider._();

/// The app's [SurfaceRunner]: another isolate, since the curve of an
/// experience with many time ranges takes many frames
/// (docs/adr/0053-content-of-surfaces-outside-the-app.md, Providing it); tests
/// override it.

final class SurfaceRunnerProvider
    extends $FunctionalProvider<SurfaceRunner, SurfaceRunner, SurfaceRunner>
    with $Provider<SurfaceRunner> {
  /// The app's [SurfaceRunner]: another isolate, since the curve of an
  /// experience with many time ranges takes many frames
  /// (docs/adr/0053-content-of-surfaces-outside-the-app.md, Providing it); tests
  /// override it.
  SurfaceRunnerProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'surfaceRunnerProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$surfaceRunnerHash();

  @$internal
  @override
  $ProviderElement<SurfaceRunner> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  SurfaceRunner create(Ref ref) {
    return surfaceRunner(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(SurfaceRunner value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<SurfaceRunner>(value),
    );
  }
}

String _$surfaceRunnerHash() => r'5e700845615285f5de32ad6d6edf00566205fb88';

/// What the surfaces outside the app show, computed again when the journal,
/// the dataset or a setting it reads changes
/// (docs/adr/0053-content-of-surfaces-outside-the-app.md).
///
/// Null while something it needs has not been read, and while the content is
/// computed: after every change. That is not [NothingActive]: a new value
/// follows, and whoever writes the content keeps the last one until then. If
/// names were hidden meanwhile, a content with a name is replaced at once by
/// the one without ([ActiveWithNames.withoutNames]).
///
/// It does not follow the clock: the content stays true as time passes, and
/// whoever writes it invalidates this provider when the content ends, to show
/// another experience that is still active, and calls [refresh] when the app
/// comes back.
///
/// A journal that cannot be read gives [NothingActive], so that no name
/// stays on show on the word of an old read, and so does a content that cannot
/// be computed. Without custom substances a custom name is hidden, without the
/// dataset no duration is known, and without the setting the window is the
/// default.

@ProviderFor(SurfaceContentNotifier)
final surfaceContentProvider = SurfaceContentNotifierProvider._();

/// What the surfaces outside the app show, computed again when the journal,
/// the dataset or a setting it reads changes
/// (docs/adr/0053-content-of-surfaces-outside-the-app.md).
///
/// Null while something it needs has not been read, and while the content is
/// computed: after every change. That is not [NothingActive]: a new value
/// follows, and whoever writes the content keeps the last one until then. If
/// names were hidden meanwhile, a content with a name is replaced at once by
/// the one without ([ActiveWithNames.withoutNames]).
///
/// It does not follow the clock: the content stays true as time passes, and
/// whoever writes it invalidates this provider when the content ends, to show
/// another experience that is still active, and calls [refresh] when the app
/// comes back.
///
/// A journal that cannot be read gives [NothingActive], so that no name
/// stays on show on the word of an old read, and so does a content that cannot
/// be computed. Without custom substances a custom name is hidden, without the
/// dataset no duration is known, and without the setting the window is the
/// default.
final class SurfaceContentNotifierProvider
    extends $NotifierProvider<SurfaceContentNotifier, SurfaceContent?> {
  /// What the surfaces outside the app show, computed again when the journal,
  /// the dataset or a setting it reads changes
  /// (docs/adr/0053-content-of-surfaces-outside-the-app.md).
  ///
  /// Null while something it needs has not been read, and while the content is
  /// computed: after every change. That is not [NothingActive]: a new value
  /// follows, and whoever writes the content keeps the last one until then. If
  /// names were hidden meanwhile, a content with a name is replaced at once by
  /// the one without ([ActiveWithNames.withoutNames]).
  ///
  /// It does not follow the clock: the content stays true as time passes, and
  /// whoever writes it invalidates this provider when the content ends, to show
  /// another experience that is still active, and calls [refresh] when the app
  /// comes back.
  ///
  /// A journal that cannot be read gives [NothingActive], so that no name
  /// stays on show on the word of an old read, and so does a content that cannot
  /// be computed. Without custom substances a custom name is hidden, without the
  /// dataset no duration is known, and without the setting the window is the
  /// default.
  SurfaceContentNotifierProvider._()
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
  String debugGetCreateSourceHash() => _$surfaceContentNotifierHash();

  @$internal
  @override
  SurfaceContentNotifier create() => SurfaceContentNotifier();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(SurfaceContent? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<SurfaceContent?>(value),
    );
  }
}

String _$surfaceContentNotifierHash() =>
    r'ca61f2c27f93a4f9d4fc2635e75742e4eacef096';

/// What the surfaces outside the app show, computed again when the journal,
/// the dataset or a setting it reads changes
/// (docs/adr/0053-content-of-surfaces-outside-the-app.md).
///
/// Null while something it needs has not been read, and while the content is
/// computed: after every change. That is not [NothingActive]: a new value
/// follows, and whoever writes the content keeps the last one until then. If
/// names were hidden meanwhile, a content with a name is replaced at once by
/// the one without ([ActiveWithNames.withoutNames]).
///
/// It does not follow the clock: the content stays true as time passes, and
/// whoever writes it invalidates this provider when the content ends, to show
/// another experience that is still active, and calls [refresh] when the app
/// comes back.
///
/// A journal that cannot be read gives [NothingActive], so that no name
/// stays on show on the word of an old read, and so does a content that cannot
/// be computed. Without custom substances a custom name is hidden, without the
/// dataset no duration is known, and without the setting the window is the
/// default.

abstract class _$SurfaceContentNotifier extends $Notifier<SurfaceContent?> {
  SurfaceContent? build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<SurfaceContent?, SurfaceContent?>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<SurfaceContent?, SurfaceContent?>,
              SurfaceContent?,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}

/// Reads the doses that can still be active and the whole of their
/// experiences, never the whole journal, and the settings and names they need.

@ProviderFor(surfaceReading)
final surfaceReadingProvider = SurfaceReadingProvider._();

/// Reads the doses that can still be active and the whole of their
/// experiences, never the whole journal, and the settings and names they need.

final class SurfaceReadingProvider
    extends $FunctionalProvider<SurfaceReading, SurfaceReading, SurfaceReading>
    with $Provider<SurfaceReading> {
  /// Reads the doses that can still be active and the whole of their
  /// experiences, never the whole journal, and the settings and names they need.
  SurfaceReadingProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'surfaceReadingProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$surfaceReadingHash();

  @$internal
  @override
  $ProviderElement<SurfaceReading> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  SurfaceReading create(Ref ref) {
    return surfaceReading(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(SurfaceReading value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<SurfaceReading>(value),
    );
  }
}

String _$surfaceReadingHash() => r'01d0839b8ab9a370049f418232920dbedf620382';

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
