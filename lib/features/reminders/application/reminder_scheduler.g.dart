// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'reminder_scheduler.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Keeps the pending notifications in step with the reminders and the journal
/// (docs/adr/0054-reminder-model-and-planner.md, Scheduling): it reads what a
/// plan needs, has it computed and gives it to the [NotificationGateway].
///
/// It plans each time the launch becomes ready, after every change of what a
/// plan reads, and when the app comes back from the background. Nothing waits
/// for it, and none of its failures reaches anyone: what is pending then stays
/// until the next plan, except the redose alerts, which go as soon as a change
/// can move them: a missing one is safer than an early one. It never asks for
/// the permission.
///
/// `ZadryaApp` keeps it for the whole run.

@ProviderFor(ReminderScheduler)
final reminderSchedulerProvider = ReminderSchedulerProvider._();

/// Keeps the pending notifications in step with the reminders and the journal
/// (docs/adr/0054-reminder-model-and-planner.md, Scheduling): it reads what a
/// plan needs, has it computed and gives it to the [NotificationGateway].
///
/// It plans each time the launch becomes ready, after every change of what a
/// plan reads, and when the app comes back from the background. Nothing waits
/// for it, and none of its failures reaches anyone: what is pending then stays
/// until the next plan, except the redose alerts, which go as soon as a change
/// can move them: a missing one is safer than an early one. It never asks for
/// the permission.
///
/// `ZadryaApp` keeps it for the whole run.
final class ReminderSchedulerProvider
    extends $NotifierProvider<ReminderScheduler, void> {
  /// Keeps the pending notifications in step with the reminders and the journal
  /// (docs/adr/0054-reminder-model-and-planner.md, Scheduling): it reads what a
  /// plan needs, has it computed and gives it to the [NotificationGateway].
  ///
  /// It plans each time the launch becomes ready, after every change of what a
  /// plan reads, and when the app comes back from the background. Nothing waits
  /// for it, and none of its failures reaches anyone: what is pending then stays
  /// until the next plan, except the redose alerts, which go as soon as a change
  /// can move them: a missing one is safer than an early one. It never asks for
  /// the permission.
  ///
  /// `ZadryaApp` keeps it for the whole run.
  ReminderSchedulerProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'reminderSchedulerProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$reminderSchedulerHash();

  @$internal
  @override
  ReminderScheduler create() => ReminderScheduler();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(void value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<void>(value),
    );
  }
}

String _$reminderSchedulerHash() => r'90adda510f0c455eb3733b5cac3e4ed5daafa992';

/// Keeps the pending notifications in step with the reminders and the journal
/// (docs/adr/0054-reminder-model-and-planner.md, Scheduling): it reads what a
/// plan needs, has it computed and gives it to the [NotificationGateway].
///
/// It plans each time the launch becomes ready, after every change of what a
/// plan reads, and when the app comes back from the background. Nothing waits
/// for it, and none of its failures reaches anyone: what is pending then stays
/// until the next plan, except the redose alerts, which go as soon as a change
/// can move them: a missing one is safer than an early one. It never asks for
/// the permission.
///
/// `ZadryaApp` keeps it for the whole run.

abstract class _$ReminderScheduler extends $Notifier<void> {
  void build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<void, void>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<void, void>,
              void,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
