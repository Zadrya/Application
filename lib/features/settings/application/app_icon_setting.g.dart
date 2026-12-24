// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'app_icon_setting.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The icon in use, as the system reports it, or null where it cannot be
/// changed (docs/adr/0059-app-icons.md, "Choosing an icon").

@ProviderFor(AppIconInUse)
final appIconInUseProvider = AppIconInUseProvider._();

/// The icon in use, as the system reports it, or null where it cannot be
/// changed (docs/adr/0059-app-icons.md, "Choosing an icon").
final class AppIconInUseProvider
    extends $AsyncNotifierProvider<AppIconInUse, AppIcon?> {
  /// The icon in use, as the system reports it, or null where it cannot be
  /// changed (docs/adr/0059-app-icons.md, "Choosing an icon").
  AppIconInUseProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'appIconInUseProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$appIconInUseHash();

  @$internal
  @override
  AppIconInUse create() => AppIconInUse();
}

String _$appIconInUseHash() => r'0546fd52f358ad0c04648be2e712fe1932eda637';

/// The icon in use, as the system reports it, or null where it cannot be
/// changed (docs/adr/0059-app-icons.md, "Choosing an icon").

abstract class _$AppIconInUse extends $AsyncNotifier<AppIcon?> {
  FutureOr<AppIcon?> build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<AsyncValue<AppIcon?>, AppIcon?>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<AsyncValue<AppIcon?>, AppIcon?>,
              AsyncValue<AppIcon?>,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
