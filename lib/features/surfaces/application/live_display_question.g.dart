// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'live_display_question.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Whether this phone can have a live display, also one the user does not
/// allow yet. Without it nothing in the app mentions one
/// (docs/adr/0062-live-display.md, "The answer").

@ProviderFor(liveDisplayOffered)
final liveDisplayOfferedProvider = LiveDisplayOfferedProvider._();

/// Whether this phone can have a live display, also one the user does not
/// allow yet. Without it nothing in the app mentions one
/// (docs/adr/0062-live-display.md, "The answer").

final class LiveDisplayOfferedProvider
    extends $FunctionalProvider<bool, bool, bool>
    with $Provider<bool> {
  /// Whether this phone can have a live display, also one the user does not
  /// allow yet. Without it nothing in the app mentions one
  /// (docs/adr/0062-live-display.md, "The answer").
  LiveDisplayOfferedProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'liveDisplayOfferedProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$liveDisplayOfferedHash();

  @$internal
  @override
  $ProviderElement<bool> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  bool create(Ref ref) {
    return liveDisplayOffered(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(bool value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<bool>(value),
    );
  }
}

String _$liveDisplayOfferedHash() =>
    r'7ded1811787dbe6e86674401b3a490b6e4b75960';

/// Whether to ask now if the user wants the live display: once the journal
/// has a dose of theirs, and only while nothing is stored. An answer that
/// cannot be read or understood is not asked for again: Settings says so.

@ProviderFor(liveDisplayQuestionDue)
final liveDisplayQuestionDueProvider = LiveDisplayQuestionDueProvider._();

/// Whether to ask now if the user wants the live display: once the journal
/// has a dose of theirs, and only while nothing is stored. An answer that
/// cannot be read or understood is not asked for again: Settings says so.

final class LiveDisplayQuestionDueProvider
    extends $FunctionalProvider<bool, bool, bool>
    with $Provider<bool> {
  /// Whether to ask now if the user wants the live display: once the journal
  /// has a dose of theirs, and only while nothing is stored. An answer that
  /// cannot be read or understood is not asked for again: Settings says so.
  LiveDisplayQuestionDueProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'liveDisplayQuestionDueProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$liveDisplayQuestionDueHash();

  @$internal
  @override
  $ProviderElement<bool> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  bool create(Ref ref) {
    return liveDisplayQuestionDue(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(bool value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<bool>(value),
    );
  }
}

String _$liveDisplayQuestionDueHash() =>
    r'84305596cf533df0c23a326f3f136bf33285b66f';
