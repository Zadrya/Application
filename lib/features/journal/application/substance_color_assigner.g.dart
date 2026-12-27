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
/// without a color is drawn as an empty ring. It tries again at the next change
/// of the journal, when the dataset can be read again, or at the next start.

@ProviderFor(SubstanceColorAssigner)
final substanceColorAssignerProvider = SubstanceColorAssignerProvider._();

/// Gives a color to every substance of the journal that has none, however it
/// came in: logged now or before there were colors, edited, or imported
/// (docs/adr/0066-substance-colors.md). `ZadryaApp` keeps it for the whole run.
///
/// Nothing waits for it, and no failure reaches the screen: a substance
/// without a color is drawn as an empty ring. It tries again at the next change
/// of the journal, when the dataset can be read again, or at the next start.
final class SubstanceColorAssignerProvider
    extends $NotifierProvider<SubstanceColorAssigner, void> {
  /// Gives a color to every substance of the journal that has none, however it
  /// came in: logged now or before there were colors, edited, or imported
  /// (docs/adr/0066-substance-colors.md). `ZadryaApp` keeps it for the whole run.
  ///
  /// Nothing waits for it, and no failure reaches the screen: a substance
  /// without a color is drawn as an empty ring. It tries again at the next change
  /// of the journal, when the dataset can be read again, or at the next start.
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
    r'2cafe7450cccca9aa31ac9b5ba3e878899bd7cbd';

/// Gives a color to every substance of the journal that has none, however it
/// came in: logged now or before there were colors, edited, or imported
/// (docs/adr/0066-substance-colors.md). `ZadryaApp` keeps it for the whole run.
///
/// Nothing waits for it, and no failure reaches the screen: a substance
/// without a color is drawn as an empty ring. It tries again at the next change
/// of the journal, when the dataset can be read again, or at the next start.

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
