// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:zadrya/features/dataset/application/dataset_update.dart';

/// What a [FakeDatasetUpdate] shows and does, without network or files.
final class FakeUpdateState {
  /// Creates the state, starting on [initial].
  new([this.initial = const DatasetUpdateState()]);

  /// What the section shows first.
  final DatasetUpdateState initial;

  /// Completes the running check that [FakeDatasetUpdate.checkNow] started.
  Completer<UpdateCheckResult>? running;

  /// How many times "Check now" ran.
  int checks = 0;

  /// How many times the user cancelled.
  int cancels = 0;

  /// How many times the automatic checks were turned off.
  int automaticOffs = 0;

  /// The override of `datasetUpdateProvider` over this state.
  Override get override =>
      datasetUpdateProvider.overrideWith(() => FakeDatasetUpdate(this));
}

/// The update controller without a client: the test ends each check.
class FakeDatasetUpdate extends DatasetUpdate {
  /// Creates the fake over [fake].
  new(this.fake);

  /// What it shows and does.
  final FakeUpdateState fake;

  @override
  DatasetUpdateState build() => fake.initial;

  @override
  Future<UpdateCheckResult?> startupCheck() async => null;

  @override
  Future<UpdateCheckResult?> checkNow() async {
    fake.checks++;
    final running = fake.running = Completer();
    state = DatasetUpdateState(phase: UpdatePhase.checking, ready: state.ready);
    final result = await running.future;
    state = DatasetUpdateState(
      result: result,
      ready: result.outcome.isNewDataset ? result.version : state.ready,
    );
    return result;
  }

  @override
  void automaticChecksOff() => fake.automaticOffs++;

  /// Moves the running check to [phase].
  void enter(UpdatePhase phase) =>
      state = DatasetUpdateState(phase: phase, ready: state.ready);

  @override
  void cancel() {
    fake.cancels++;
    fake.running!.complete(
      const UpdateCheckResult(UpdateCheckOutcome.cancelled),
    );
  }
}
