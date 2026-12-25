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
/// The state is whether the last plan could not be made, for the screens: the
/// reminders may then not come as planned. What the system did with a plan is
/// the state of the [NotificationGateway].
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
/// The state is whether the last plan could not be made, for the screens: the
/// reminders may then not come as planned. What the system did with a plan is
/// the state of the [NotificationGateway].
///
/// `ZadryaApp` keeps it for the whole run.
final class ReminderSchedulerProvider
    extends $NotifierProvider<ReminderScheduler, bool> {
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
  /// The state is whether the last plan could not be made, for the screens: the
  /// reminders may then not come as planned. What the system did with a plan is
  /// the state of the [NotificationGateway].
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
  Override overrideWithValue(bool value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<bool>(value),
    );
  }
}

String _$reminderSchedulerHash() => r'f1a24fe47255d743275337937511bc8316c74bf5';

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
/// The state is whether the last plan could not be made, for the screens: the
/// reminders may then not come as planned. What the system did with a plan is
/// the state of the [NotificationGateway].
///
/// `ZadryaApp` keeps it for the whole run.

abstract class _$ReminderScheduler extends $Notifier<bool> {
  bool build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<bool, bool>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<bool, bool>,
              bool,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
