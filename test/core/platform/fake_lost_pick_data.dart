// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:zadrya/core/platform/lost_pick_data.dart';

/// What the Android picker keeps about a lost pick, in memory. It outlives
/// the ports of one run, as the preferences file outlives a process.
final class FakeLostPickData implements LostPickData {
  /// Creates it, holding a file name if [stored].
  new({this.stored = false});

  /// Whether a file name is kept.
  bool stored;

  /// Whether [clear] fails, leaving what is [stored].
  bool fails = false;

  /// While set, the plugin still copies the file: [clear] waits for it.
  Completer<void>? copying;

  /// Called at the start of each [clear].
  void Function()? onClear;

  @override
  Future<void> clear() async {
    onClear?.call();
    await copying?.future;
    if (fails) throw const LostPickDataException();
    stored = false;
  }
}
