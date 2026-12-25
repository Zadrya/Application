// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'reminder_settings.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Whether the user allows notifications. The user can change it in the system
/// settings, so the screen reads it again when it comes back.

@ProviderFor(notificationPermission)
final notificationPermissionProvider = NotificationPermissionProvider._();

/// Whether the user allows notifications. The user can change it in the system
/// settings, so the screen reads it again when it comes back.

final class NotificationPermissionProvider
    extends
        $FunctionalProvider<
          AsyncValue<NotificationPermission>,
          NotificationPermission,
          FutureOr<NotificationPermission>
        >
    with
        $FutureModifier<NotificationPermission>,
        $FutureProvider<NotificationPermission> {
  /// Whether the user allows notifications. The user can change it in the system
  /// settings, so the screen reads it again when it comes back.
  NotificationPermissionProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'notificationPermissionProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$notificationPermissionHash();

  @$internal
  @override
  $FutureProviderElement<NotificationPermission> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<NotificationPermission> create(Ref ref) {
    return notificationPermission(ref);
  }
}

String _$notificationPermissionHash() =>
    r'e689626cf8db679c3976ce7296689dd344ffacf5';

/// What the reminder screens do besides one write. It outlives them: the
/// question of the system can be answered after the user left.

@ProviderFor(reminderSettings)
final reminderSettingsProvider = ReminderSettingsProvider._();

/// What the reminder screens do besides one write. It outlives them: the
/// question of the system can be answered after the user left.

final class ReminderSettingsProvider
    extends
        $FunctionalProvider<
          ReminderSettings,
          ReminderSettings,
          ReminderSettings
        >
    with $Provider<ReminderSettings> {
  /// What the reminder screens do besides one write. It outlives them: the
  /// question of the system can be answered after the user left.
  ReminderSettingsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'reminderSettingsProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$reminderSettingsHash();

  @$internal
  @override
  $ProviderElement<ReminderSettings> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  ReminderSettings create(Ref ref) {
    return reminderSettings(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ReminderSettings value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ReminderSettings>(value),
    );
  }
}

String _$reminderSettingsHash() => r'e25a54c8e78f3e26becfe6180828af01edfb6500';
