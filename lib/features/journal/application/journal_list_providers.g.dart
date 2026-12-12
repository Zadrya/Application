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
///
/// The dataset is never waited for: until it is read, the list is built
/// without its aliases, and it is built again once the dataset arrives
/// (docs/adr/0035-journal-list.md, Failing closed).

@ProviderFor(journalListSource)
final journalListSourceProvider = JournalListSourceProvider._();

/// The journal list. Fails when the experiences or the ingestions cannot be
/// read, so the screen never shows an empty journal for a read that failed;
/// a dataset or custom substances that cannot be read only lose the aliases
/// or the custom names, and the screen says so (as the calendar does).
///
/// The dataset is never waited for: until it is read, the list is built
/// without its aliases, and it is built again once the dataset arrives
/// (docs/adr/0035-journal-list.md, Failing closed).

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
  ///
  /// The dataset is never waited for: until it is read, the list is built
  /// without its aliases, and it is built again once the dataset arrives
  /// (docs/adr/0035-journal-list.md, Failing closed).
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

String _$journalListSourceHash() => r'c7d035c2d39be7d1412bfb3d2d7aed30332d4a57';
