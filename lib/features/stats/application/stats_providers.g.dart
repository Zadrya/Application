// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'stats_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Everything the stats screens read, through the journal's data layer
/// (docs/adr/0026-journal-data-layer.md). Any read that fails makes the
/// whole result an error, so the screens never show stats or tolerance
/// built from part of the journal (docs/adr/0033-stats-and-tolerance-screens.md).

@ProviderFor(statsSources)
final statsSourcesProvider = StatsSourcesProvider._();

/// Everything the stats screens read, through the journal's data layer
/// (docs/adr/0026-journal-data-layer.md). Any read that fails makes the
/// whole result an error, so the screens never show stats or tolerance
/// built from part of the journal (docs/adr/0033-stats-and-tolerance-screens.md).

final class StatsSourcesProvider
    extends
        $FunctionalProvider<
          AsyncValue<StatsSources>,
          StatsSources,
          FutureOr<StatsSources>
        >
    with $FutureModifier<StatsSources>, $FutureProvider<StatsSources> {
  /// Everything the stats screens read, through the journal's data layer
  /// (docs/adr/0026-journal-data-layer.md). Any read that fails makes the
  /// whole result an error, so the screens never show stats or tolerance
  /// built from part of the journal (docs/adr/0033-stats-and-tolerance-screens.md).
  StatsSourcesProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'statsSourcesProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$statsSourcesHash();

  @$internal
  @override
  $FutureProviderElement<StatsSources> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<StatsSources> create(Ref ref) {
    return statsSources(ref);
  }
}

String _$statsSourcesHash() => r'95802dc2106cbb8e02b6f310409417c9b672d1e4';
