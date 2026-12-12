// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'journal_list_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The journal list. Fails when the experiences or the ingestions cannot be
/// read, so the screen never shows an empty journal for a read that failed;
/// a dataset or custom substances that cannot be read only lose the aliases
/// or the custom names, and the screen says so (as the calendar does).

@ProviderFor(journalListSource)
final journalListSourceProvider = JournalListSourceProvider._();

/// The journal list. Fails when the experiences or the ingestions cannot be
/// read, so the screen never shows an empty journal for a read that failed;
/// a dataset or custom substances that cannot be read only lose the aliases
/// or the custom names, and the screen says so (as the calendar does).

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
  /// The journal list. Fails when the experiences or the ingestions cannot be
  /// read, so the screen never shows an empty journal for a read that failed;
  /// a dataset or custom substances that cannot be read only lose the aliases
  /// or the custom names, and the screen says so (as the calendar does).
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

String _$journalListSourceHash() => r'd5dec12ce43b3bee114f483fc5b8c15bc755addd';
