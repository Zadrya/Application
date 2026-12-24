// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'name_visibility_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Whether substance names may be shown outside the app: the only thing a
/// widget, a notification or a Live Activity asks to know it
/// (docs/adr/0052-substance-names-outside-the-app.md).
///
/// False until the setting has been read, and whenever it cannot be. Listen
/// to it rather than reading it once, and update what is already on show
/// when it changes.

@ProviderFor(substanceNamesVisible)
final substanceNamesVisibleProvider = SubstanceNamesVisibleProvider._();

/// Whether substance names may be shown outside the app: the only thing a
/// widget, a notification or a Live Activity asks to know it
/// (docs/adr/0052-substance-names-outside-the-app.md).
///
/// False until the setting has been read, and whenever it cannot be. Listen
/// to it rather than reading it once, and update what is already on show
/// when it changes.

final class SubstanceNamesVisibleProvider
    extends $FunctionalProvider<bool, bool, bool>
    with $Provider<bool> {
  /// Whether substance names may be shown outside the app: the only thing a
  /// widget, a notification or a Live Activity asks to know it
  /// (docs/adr/0052-substance-names-outside-the-app.md).
  ///
  /// False until the setting has been read, and whenever it cannot be. Listen
  /// to it rather than reading it once, and update what is already on show
  /// when it changes.
  SubstanceNamesVisibleProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'substanceNamesVisibleProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$substanceNamesVisibleHash();

  @$internal
  @override
  $ProviderElement<bool> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  bool create(Ref ref) {
    return substanceNamesVisible(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(bool value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<bool>(value),
    );
  }
}

String _$substanceNamesVisibleHash() =>
    r'9f2266b25187796de1b62eef077c5158e74897f9';

/// Whether the setting has been read, or could not be. Until then
/// [substanceNamesVisible] is false without knowing, so names that are already
/// outside the app wait for this before they are removed. It never says that a
/// name may be shown.
///
/// False while the database is not open: a launch that is not ready says
/// nothing about the setting.

@ProviderFor(substanceNamesDecided)
final substanceNamesDecidedProvider = SubstanceNamesDecidedProvider._();

/// Whether the setting has been read, or could not be. Until then
/// [substanceNamesVisible] is false without knowing, so names that are already
/// outside the app wait for this before they are removed. It never says that a
/// name may be shown.
///
/// False while the database is not open: a launch that is not ready says
/// nothing about the setting.

final class SubstanceNamesDecidedProvider
    extends $FunctionalProvider<bool, bool, bool>
    with $Provider<bool> {
  /// Whether the setting has been read, or could not be. Until then
  /// [substanceNamesVisible] is false without knowing, so names that are already
  /// outside the app wait for this before they are removed. It never says that a
  /// name may be shown.
  ///
  /// False while the database is not open: a launch that is not ready says
  /// nothing about the setting.
  SubstanceNamesDecidedProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'substanceNamesDecidedProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$substanceNamesDecidedHash();

  @$internal
  @override
  $ProviderElement<bool> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  bool create(Ref ref) {
    return substanceNamesDecided(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(bool value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<bool>(value),
    );
  }
}

String _$substanceNamesDecidedHash() =>
    r'1a66f980ebce5c6edf490b8b01f86b42284a5eb6';
