// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'export_service.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The export's temporary files. Kept alive, so an export waits for the
/// sweep of the start (ADR 0044).

@ProviderFor(exportStaging)
final exportStagingProvider = ExportStagingProvider._();

/// The export's temporary files. Kept alive, so an export waits for the
/// sweep of the start (ADR 0044).

final class ExportStagingProvider
    extends $FunctionalProvider<ExportStaging, ExportStaging, ExportStaging>
    with $Provider<ExportStaging> {
  /// The export's temporary files. Kept alive, so an export waits for the
  /// sweep of the start (ADR 0044).
  ExportStagingProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'exportStagingProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$exportStagingHash();

  @$internal
  @override
  $ProviderElement<ExportStaging> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  ExportStaging create(Ref ref) {
    return exportStaging(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ExportStaging value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ExportStaging>(value),
    );
  }
}

String _$exportStagingHash() => r'9cf677258a95509f39ee1137984157e349698be9';

/// The system share sheet; tests override it.

@ProviderFor(shareSheet)
final shareSheetProvider = ShareSheetProvider._();

/// The system share sheet; tests override it.

final class ShareSheetProvider
    extends $FunctionalProvider<ShareSheet, ShareSheet, ShareSheet>
    with $Provider<ShareSheet> {
  /// The system share sheet; tests override it.
  ShareSheetProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'shareSheetProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$shareSheetHash();

  @$internal
  @override
  $ProviderElement<ShareSheet> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  ShareSheet create(Ref ref) {
    return shareSheet(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ShareSheet value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ShareSheet>(value),
    );
  }
}

String _$shareSheetHash() => r'3410f720ba08a017f9742e7562cddcc6bc5ebd35';

/// Sweeps the temporary files a crash or a share left, once per start
/// (ADR 0044). Nothing waits for it and it never fails.

@ProviderFor(exportStartupSweep)
final exportStartupSweepProvider = ExportStartupSweepProvider._();

/// Sweeps the temporary files a crash or a share left, once per start
/// (ADR 0044). Nothing waits for it and it never fails.

final class ExportStartupSweepProvider
    extends $FunctionalProvider<AsyncValue<void>, void, FutureOr<void>>
    with $FutureModifier<void>, $FutureProvider<void> {
  /// Sweeps the temporary files a crash or a share left, once per start
  /// (ADR 0044). Nothing waits for it and it never fails.
  ExportStartupSweepProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'exportStartupSweepProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$exportStartupSweepHash();

  @$internal
  @override
  $FutureProviderElement<void> $createElement($ProviderPointer pointer) =>
      $FutureProviderElement(pointer);

  @override
  FutureOr<void> create(Ref ref) {
    return exportStartupSweep(ref);
  }
}

String _$exportStartupSweepHash() =>
    r'b1352e5ee9a655c5d5e612f6d25d723256416182';

/// The app's [ExportService], which every export goes through. Kept alive:
/// an export left behind by its screen still has to delete its file.
///
/// Its stop is registered with [WorkInFlight] for the wipe (ADR 0043), and
/// stays registered: a service this provider ever replaced could still have
/// an export under way.

@ProviderFor(exportService)
final exportServiceProvider = ExportServiceProvider._();

/// The app's [ExportService], which every export goes through. Kept alive:
/// an export left behind by its screen still has to delete its file.
///
/// Its stop is registered with [WorkInFlight] for the wipe (ADR 0043), and
/// stays registered: a service this provider ever replaced could still have
/// an export under way.

final class ExportServiceProvider
    extends $FunctionalProvider<ExportService, ExportService, ExportService>
    with $Provider<ExportService> {
  /// The app's [ExportService], which every export goes through. Kept alive:
  /// an export left behind by its screen still has to delete its file.
  ///
  /// Its stop is registered with [WorkInFlight] for the wipe (ADR 0043), and
  /// stays registered: a service this provider ever replaced could still have
  /// an export under way.
  ExportServiceProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'exportServiceProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$exportServiceHash();

  @$internal
  @override
  $ProviderElement<ExportService> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  ExportService create(Ref ref) {
    return exportService(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ExportService value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ExportService>(value),
    );
  }
}

String _$exportServiceHash() => r'c8ebffdfb16a3ddc0bdcffd85a1813be670732bc';
