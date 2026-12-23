// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'reminder_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The reminders and alerts (docs/adr/0054-reminder-model-and-planner.md).

@ProviderFor(reminderRepository)
final reminderRepositoryProvider = ReminderRepositoryProvider._();

/// The reminders and alerts (docs/adr/0054-reminder-model-and-planner.md).

final class ReminderRepositoryProvider
    extends
        $FunctionalProvider<
          ReminderRepository,
          ReminderRepository,
          ReminderRepository
        >
    with $Provider<ReminderRepository> {
  /// The reminders and alerts (docs/adr/0054-reminder-model-and-planner.md).
  ReminderRepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'reminderRepositoryProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$reminderRepositoryHash();

  @$internal
  @override
  $ProviderElement<ReminderRepository> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  ReminderRepository create(Ref ref) {
    return reminderRepository(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ReminderRepository value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ReminderRepository>(value),
    );
  }
}

String _$reminderRepositoryHash() =>
    r'0eae34a1ffc8ce87c395dc6680577588a706215f';

/// Every reminder, on or off, oldest first.

@ProviderFor(reminders)
final remindersProvider = RemindersProvider._();

/// Every reminder, on or off, oldest first.

final class RemindersProvider
    extends
        $FunctionalProvider<
          AsyncValue<JournalRead<Reminder>>,
          JournalRead<Reminder>,
          Stream<JournalRead<Reminder>>
        >
    with
        $FutureModifier<JournalRead<Reminder>>,
        $StreamProvider<JournalRead<Reminder>> {
  /// Every reminder, on or off, oldest first.
  RemindersProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'remindersProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$remindersHash();

  @$internal
  @override
  $StreamProviderElement<JournalRead<Reminder>> $createElement(
    $ProviderPointer pointer,
  ) => $StreamProviderElement(pointer);

  @override
  Stream<JournalRead<Reminder>> create(Ref ref) {
    return reminders(ref);
  }
}

String _$remindersHash() => r'f488fe1d2b1e87654ec63755487fed3b07fa6c02';
