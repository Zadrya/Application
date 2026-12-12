// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'journal_list_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The journal list. Fails when the journal cannot be read, so the screen
/// never shows an empty journal for a read that failed; a dataset that
/// cannot be read only loses the aliases, and says so.

@ProviderFor(journalListSource)
final journalListSourceProvider = JournalListSourceProvider._();

/// The journal list. Fails when the journal cannot be read, so the screen
/// never shows an empty journal for a read that failed; a dataset that
/// cannot be read only loses the aliases, and says so.

final class JournalListSourceProvider
    extends
        $FunctionalProvider<
          AsyncValue<JournalListSource>,
          JournalListSource,
          FutureOr<JournalListSource>
        >
    with
        $FutureModifier<JournalListSource>,
        $FutureProvider<JournalListSource> {
  /// The journal list. Fails when the journal cannot be read, so the screen
  /// never shows an empty journal for a read that failed; a dataset that
  /// cannot be read only loses the aliases, and says so.
  JournalListSourceProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'journalListSourceProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$journalListSourceHash();

  @$internal
  @override
  $FutureProviderElement<JournalListSource> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<JournalListSource> create(Ref ref) {
    return journalListSource(ref);
  }
}

String _$journalListSourceHash() => r'92c147ea380e4316574c454c4d6eb3da1d717c63';
