// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'substance_color_assigner.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Gives a color to every substance of the journal that has none, however it
/// came in: logged now or before there were colors, edited, or imported
/// (docs/adr/0066-substance-colors.md). `ZadryaApp` keeps it for the whole run.
///
/// Nothing waits for it, and no failure reaches the screen: a substance
/// without a color is drawn as an empty ring, and the next change or start
/// tries again.

@ProviderFor(SubstanceColorAssigner)
final substanceColorAssignerProvider = SubstanceColorAssignerProvider._();

/// Gives a color to every substance of the journal that has none, however it
/// came in: logged now or before there were colors, edited, or imported
/// (docs/adr/0066-substance-colors.md). `ZadryaApp` keeps it for the whole run.
///
/// Nothing waits for it, and no failure reaches the screen: a substance
/// without a color is drawn as an empty ring, and the next change or start
/// tries again.
final class SubstanceColorAssignerProvider
    extends $NotifierProvider<SubstanceColorAssigner, void> {
  /// Gives a color to every substance of the journal that has none, however it
  /// came in: logged now or before there were colors, edited, or imported
  /// (docs/adr/0066-substance-colors.md). `ZadryaApp` keeps it for the whole run.
  ///
  /// Nothing waits for it, and no failure reaches the screen: a substance
  /// without a color is drawn as an empty ring, and the next change or start
  /// tries again.
  SubstanceColorAssignerProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'substanceColorAssignerProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$substanceColorAssignerHash();

  @$internal
  @override
  SubstanceColorAssigner create() => SubstanceColorAssigner();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(void value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<void>(value),
    );
  }
}

String _$substanceColorAssignerHash() =>
    r'd399e049b3c709462ddc22cc8c989f4a2d59d3cd';

/// Gives a color to every substance of the journal that has none, however it
/// came in: logged now or before there were colors, edited, or imported
/// (docs/adr/0066-substance-colors.md). `ZadryaApp` keeps it for the whole run.
///
/// Nothing waits for it, and no failure reaches the screen: a substance
/// without a color is drawn as an empty ring, and the next change or start
/// tries again.

abstract class _$SubstanceColorAssigner extends $Notifier<void> {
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
