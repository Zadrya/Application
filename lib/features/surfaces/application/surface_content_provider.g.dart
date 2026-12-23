// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'surface_content_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// What the surfaces outside the app show, computed again when the journal,
/// the dataset or a setting it reads changes, and null until all have been
/// read once (docs/adr/0053-content-of-surfaces-outside-the-app.md).
///
/// It does not follow the clock: the content stays true as time passes, and
/// whoever writes it invalidates this provider when the app comes back or
/// the content ends, to show another experience that is still active.
///
/// A journal that cannot be read gives [NothingActive], so that no name
/// stays on show on the word of an old read. Without custom substances a
/// custom name is hidden, without the dataset no duration is known, and
/// without the setting the window is the default.

@ProviderFor(surfaceContent)
final surfaceContentProvider = SurfaceContentProvider._();

/// What the surfaces outside the app show, computed again when the journal,
/// the dataset or a setting it reads changes, and null until all have been
/// read once (docs/adr/0053-content-of-surfaces-outside-the-app.md).
///
/// It does not follow the clock: the content stays true as time passes, and
/// whoever writes it invalidates this provider when the app comes back or
/// the content ends, to show another experience that is still active.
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
  /// the dataset or a setting it reads changes, and null until all have been
  /// read once (docs/adr/0053-content-of-surfaces-outside-the-app.md).
  ///
  /// It does not follow the clock: the content stays true as time passes, and
  /// whoever writes it invalidates this provider when the app comes back or
  /// the content ends, to show another experience that is still active.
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

String _$surfaceContentHash() => r'94686270164a3123b285774078a5890973ef4c15';
