// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'app_database_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The encrypted database the first launch opened (ADR 0013). It exists
/// only once the launch is ready: before that, and on ports that hold no
/// database, reading it throws a [StateError], so nothing can read or write
/// the journal before the key, the database and the onboarding are done.
/// The ports own and close it. Tests override this provider with an
/// in-memory database (docs/adr/0026-journal-data-layer.md, "Providers").

@ProviderFor(appDatabase)
final appDatabaseProvider = AppDatabaseProvider._();

/// The encrypted database the first launch opened (ADR 0013). It exists
/// only once the launch is ready: before that, and on ports that hold no
/// database, reading it throws a [StateError], so nothing can read or write
/// the journal before the key, the database and the onboarding are done.
/// The ports own and close it. Tests override this provider with an
/// in-memory database (docs/adr/0026-journal-data-layer.md, "Providers").

final class AppDatabaseProvider
    extends $FunctionalProvider<AppDatabase, AppDatabase, AppDatabase>
    with $Provider<AppDatabase> {
  /// The encrypted database the first launch opened (ADR 0013). It exists
  /// only once the launch is ready: before that, and on ports that hold no
  /// database, reading it throws a [StateError], so nothing can read or write
  /// the journal before the key, the database and the onboarding are done.
  /// The ports own and close it. Tests override this provider with an
  /// in-memory database (docs/adr/0026-journal-data-layer.md, "Providers").
  AppDatabaseProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'appDatabaseProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$appDatabaseHash();

  @$internal
  @override
  $ProviderElement<AppDatabase> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  AppDatabase create(Ref ref) {
    return appDatabase(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(AppDatabase value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<AppDatabase>(value),
    );
  }
}

String _$appDatabaseHash() => r'422b68e60351c04cb2f6966a770dcfe32cf76537';
