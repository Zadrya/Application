// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'surface_writer.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Keeps the file the widgets read up to date, and is the only one that calls
/// [SurfaceStore.write]
/// (docs/adr/0053-content-of-surfaces-outside-the-app.md, "Keeping the file up
/// to date").
///
/// It works only while the launch is ready: a file found before the onboarding
/// is done is of an earlier journal (ADR 0057), so nothing may write one then.
/// It asks whether a widget that shows the file is installed each time the
/// launch becomes ready, when the app comes back, and before every write;
/// without one it reads nothing of the journal. [surfaceStepFor] decides what
/// happens to the file.
///
/// Nothing waits for it, and no failure is logged or shown. `ZadryaApp` keeps
/// it for the whole run.

@ProviderFor(SurfaceWriter)
final surfaceWriterProvider = SurfaceWriterProvider._();

/// Keeps the file the widgets read up to date, and is the only one that calls
/// [SurfaceStore.write]
/// (docs/adr/0053-content-of-surfaces-outside-the-app.md, "Keeping the file up
/// to date").
///
/// It works only while the launch is ready: a file found before the onboarding
/// is done is of an earlier journal (ADR 0057), so nothing may write one then.
/// It asks whether a widget that shows the file is installed each time the
/// launch becomes ready, when the app comes back, and before every write;
/// without one it reads nothing of the journal. [surfaceStepFor] decides what
/// happens to the file.
///
/// Nothing waits for it, and no failure is logged or shown. `ZadryaApp` keeps
/// it for the whole run.
final class SurfaceWriterProvider
    extends $NotifierProvider<SurfaceWriter, void> {
  /// Keeps the file the widgets read up to date, and is the only one that calls
  /// [SurfaceStore.write]
  /// (docs/adr/0053-content-of-surfaces-outside-the-app.md, "Keeping the file up
  /// to date").
  ///
  /// It works only while the launch is ready: a file found before the onboarding
  /// is done is of an earlier journal (ADR 0057), so nothing may write one then.
  /// It asks whether a widget that shows the file is installed each time the
  /// launch becomes ready, when the app comes back, and before every write;
  /// without one it reads nothing of the journal. [surfaceStepFor] decides what
  /// happens to the file.
  ///
  /// Nothing waits for it, and no failure is logged or shown. `ZadryaApp` keeps
  /// it for the whole run.
  SurfaceWriterProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'surfaceWriterProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$surfaceWriterHash();

  @$internal
  @override
  SurfaceWriter create() => SurfaceWriter();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(void value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<void>(value),
    );
  }
}

String _$surfaceWriterHash() => r'cc05362a3568590e2d88a03d657becf6c02bad3d';

/// Keeps the file the widgets read up to date, and is the only one that calls
/// [SurfaceStore.write]
/// (docs/adr/0053-content-of-surfaces-outside-the-app.md, "Keeping the file up
/// to date").
///
/// It works only while the launch is ready: a file found before the onboarding
/// is done is of an earlier journal (ADR 0057), so nothing may write one then.
/// It asks whether a widget that shows the file is installed each time the
/// launch becomes ready, when the app comes back, and before every write;
/// without one it reads nothing of the journal. [surfaceStepFor] decides what
/// happens to the file.
///
/// Nothing waits for it, and no failure is logged or shown. `ZadryaApp` keeps
/// it for the whole run.

abstract class _$SurfaceWriter extends $Notifier<void> {
  void build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<void, void>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<void, void>,
              void,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
