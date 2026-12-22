// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'import_flow.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The system's file picker; tests override it.

@ProviderFor(importFilePicker)
final importFilePickerProvider = ImportFilePickerProvider._();

/// The system's file picker; tests override it.

final class ImportFilePickerProvider
    extends
        $FunctionalProvider<
          ImportFilePicker,
          ImportFilePicker,
          ImportFilePicker
        >
    with $Provider<ImportFilePicker> {
  /// The system's file picker; tests override it.
  ImportFilePickerProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'importFilePickerProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$importFilePickerHash();

  @$internal
  @override
  $ProviderElement<ImportFilePicker> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  ImportFilePicker create(Ref ref) {
    return importFilePicker(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ImportFilePicker value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ImportFilePicker>(value),
    );
  }
}

String _$importFilePickerHash() => r'190ea3e804824192fe509592f8caca607b63ee52';

/// Makes the reader of one import, over the export schema of the assets.

@ProviderFor(importReaderFactory)
final importReaderFactoryProvider = ImportReaderFactoryProvider._();

/// Makes the reader of one import, over the export schema of the assets.

final class ImportReaderFactoryProvider
    extends
        $FunctionalProvider<
          Future<ImportReader> Function(),
          Future<ImportReader> Function(),
          Future<ImportReader> Function()
        >
    with $Provider<Future<ImportReader> Function()> {
  /// Makes the reader of one import, over the export schema of the assets.
  ImportReaderFactoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'importReaderFactoryProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$importReaderFactoryHash();

  @$internal
  @override
  $ProviderElement<Future<ImportReader> Function()> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  Future<ImportReader> Function() create(Ref ref) {
    return importReaderFactory(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(Future<ImportReader> Function() value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<Future<ImportReader> Function()>(
        value,
      ),
    );
  }
}

String _$importReaderFactoryHash() =>
    r'0c90540fba1fd8c7d29816886912b5a08075bd07';

/// Makes the writer of one import, over the open database.

@ProviderFor(importWriterFactory)
final importWriterFactoryProvider = ImportWriterFactoryProvider._();

/// Makes the writer of one import, over the open database.

final class ImportWriterFactoryProvider
    extends
        $FunctionalProvider<
          ImportWriter Function(),
          ImportWriter Function(),
          ImportWriter Function()
        >
    with $Provider<ImportWriter Function()> {
  /// Makes the writer of one import, over the open database.
  ImportWriterFactoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'importWriterFactoryProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$importWriterFactoryHash();

  @$internal
  @override
  $ProviderElement<ImportWriter Function()> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  ImportWriter Function() create(Ref ref) {
    return importWriterFactory(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ImportWriter Function() value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ImportWriter Function()>(value),
    );
  }
}

String _$importWriterFactoryHash() =>
    r'8ad9123be4d988beccb478b7b130076f7929f1a5';

/// Makes the writer of an import that ends the onboarding, over the database
/// the launch opened (docs/adr/0051-onboarding-import.md).

@ProviderFor(onboardingImportWriterFactory)
final onboardingImportWriterFactoryProvider =
    OnboardingImportWriterFactoryProvider._();

/// Makes the writer of an import that ends the onboarding, over the database
/// the launch opened (docs/adr/0051-onboarding-import.md).

final class OnboardingImportWriterFactoryProvider
    extends
        $FunctionalProvider<
          ImportWriter Function(),
          ImportWriter Function(),
          ImportWriter Function()
        >
    with $Provider<ImportWriter Function()> {
  /// Makes the writer of an import that ends the onboarding, over the database
  /// the launch opened (docs/adr/0051-onboarding-import.md).
  OnboardingImportWriterFactoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'onboardingImportWriterFactoryProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$onboardingImportWriterFactoryHash();

  @$internal
  @override
  $ProviderElement<ImportWriter Function()> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  ImportWriter Function() create(Ref ref) {
    return onboardingImportWriterFactory(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ImportWriter Function() value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ImportWriter Function()>(value),
    );
  }
}

String _$onboardingImportWriterFactoryHash() =>
    r'5404928654c71246e480c2f8c8201edaea617fcf';

/// What the import that ended the onboarding did, until the user has been told
/// (docs/adr/0051-onboarding-import.md); null when there is nothing to tell.
/// The launch goes on to the tabs, so the screens of the import are gone by
/// then.

@ProviderFor(LastOnboardingImport)
final lastOnboardingImportProvider = LastOnboardingImportProvider._();

/// What the import that ended the onboarding did, until the user has been told
/// (docs/adr/0051-onboarding-import.md); null when there is nothing to tell.
/// The launch goes on to the tabs, so the screens of the import are gone by
/// then.
final class LastOnboardingImportProvider
    extends $NotifierProvider<LastOnboardingImport, ImportSummary?> {
  /// What the import that ended the onboarding did, until the user has been told
  /// (docs/adr/0051-onboarding-import.md); null when there is nothing to tell.
  /// The launch goes on to the tabs, so the screens of the import are gone by
  /// then.
  LastOnboardingImportProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'lastOnboardingImportProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$lastOnboardingImportHash();

  @$internal
  @override
  LastOnboardingImport create() => LastOnboardingImport();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ImportSummary? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ImportSummary?>(value),
    );
  }
}

String _$lastOnboardingImportHash() =>
    r'af86fc68baf1478ba1811c6ccaf4523ab049b49c';

/// What the import that ended the onboarding did, until the user has been told
/// (docs/adr/0051-onboarding-import.md); null when there is nothing to tell.
/// The launch goes on to the tabs, so the screens of the import are gone by
/// then.

abstract class _$LastOnboardingImport extends $Notifier<ImportSummary?> {
  ImportSummary? build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<ImportSummary?, ImportSummary?>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<ImportSummary?, ImportSummary?>,
              ImportSummary?,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}

/// The import of UC-12, step by step (docs/adr/0050-import-flow.md): the
/// screens show its state and call its actions. An action that does not fit
/// the state does nothing, so a second tap is harmless; none throws for what
/// happens to the file, the journal or the device.
///
/// Picked while the launch waits at the choice of the onboarding, an import
/// ends the onboarding (docs/adr/0051-onboarding-import.md): it is only a
/// merge, its last step also opens the tabs, and its summary goes to
/// [lastOnboardingImportProvider] instead of an [ImportFlowDone].
///
/// Kept alive, so that an import its screen left still deletes the picker's
/// copy and is still stopped by a wipe. The screen calls [cancel] when it
/// closes.

@ProviderFor(ImportFlow)
final importFlowProvider = ImportFlowProvider._();

/// The import of UC-12, step by step (docs/adr/0050-import-flow.md): the
/// screens show its state and call its actions. An action that does not fit
/// the state does nothing, so a second tap is harmless; none throws for what
/// happens to the file, the journal or the device.
///
/// Picked while the launch waits at the choice of the onboarding, an import
/// ends the onboarding (docs/adr/0051-onboarding-import.md): it is only a
/// merge, its last step also opens the tabs, and its summary goes to
/// [lastOnboardingImportProvider] instead of an [ImportFlowDone].
///
/// Kept alive, so that an import its screen left still deletes the picker's
/// copy and is still stopped by a wipe. The screen calls [cancel] when it
/// closes.
final class ImportFlowProvider
    extends $NotifierProvider<ImportFlow, ImportFlowState> {
  /// The import of UC-12, step by step (docs/adr/0050-import-flow.md): the
  /// screens show its state and call its actions. An action that does not fit
  /// the state does nothing, so a second tap is harmless; none throws for what
  /// happens to the file, the journal or the device.
  ///
  /// Picked while the launch waits at the choice of the onboarding, an import
  /// ends the onboarding (docs/adr/0051-onboarding-import.md): it is only a
  /// merge, its last step also opens the tabs, and its summary goes to
  /// [lastOnboardingImportProvider] instead of an [ImportFlowDone].
  ///
  /// Kept alive, so that an import its screen left still deletes the picker's
  /// copy and is still stopped by a wipe. The screen calls [cancel] when it
  /// closes.
  ImportFlowProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'importFlowProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$importFlowHash();

  @$internal
  @override
  ImportFlow create() => ImportFlow();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ImportFlowState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ImportFlowState>(value),
    );
  }
}

String _$importFlowHash() => r'47f10012e966b26030b8516a608ab0c489146d7a';

/// The import of UC-12, step by step (docs/adr/0050-import-flow.md): the
/// screens show its state and call its actions. An action that does not fit
/// the state does nothing, so a second tap is harmless; none throws for what
/// happens to the file, the journal or the device.
///
/// Picked while the launch waits at the choice of the onboarding, an import
/// ends the onboarding (docs/adr/0051-onboarding-import.md): it is only a
/// merge, its last step also opens the tabs, and its summary goes to
/// [lastOnboardingImportProvider] instead of an [ImportFlowDone].
///
/// Kept alive, so that an import its screen left still deletes the picker's
/// copy and is still stopped by a wipe. The screen calls [cancel] when it
/// closes.

abstract class _$ImportFlow extends $Notifier<ImportFlowState> {
  ImportFlowState build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<ImportFlowState, ImportFlowState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<ImportFlowState, ImportFlowState>,
              ImportFlowState,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
