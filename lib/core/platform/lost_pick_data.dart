// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'lost_pick_data.g.dart';

/// What the file picker keeps about a pick was not deleted.
///
/// It carries nothing of the platform error, which can hold the file's name.
final class LostPickDataException implements Exception {
  /// Creates the failure.
  const new();

  @override
  String toString() => 'LostPickDataException()';
}

/// What file_picker keeps outside the app's directories about a pick whose
/// activity Android ended while the picker was open: the name and the address
/// of the file, in preferences of its own (`flutter_file_picker_lost_data`).
/// The app never uses it, since the user starts the import again (ADR 0050),
/// so every start and the wipe (ADR 0043) delete it.
abstract interface class LostPickData {
  /// The implementation for [platform] (default: the current one). Only the
  /// Android picker keeps anything.
  factory forPlatform([TargetPlatform? platform]) =>
      (platform ?? defaultTargetPlatform) == TargetPlatform.android
      ? MethodChannelLostPickData()
      : const NoLostPickData();

  /// Deletes it, durably against the end of the process. While the plugin
  /// still copies the file of such a pick this completes only once that copy
  /// has ended, which can take long. Throws a [LostPickDataException].
  Future<void> clear();
}

/// The Android implementation, over the `io.github.zadrya.app/lost_pick`
/// channel, answered in `LostPickHandler.kt`.
final class MethodChannelLostPickData implements LostPickData {
  /// Creates the implementation over the app's channel.
  new();

  /// The name of the platform channel, shared with the native handler.
  static const channelName = 'io.github.zadrya.app/lost_pick';

  static const _channel = MethodChannel(channelName);

  Future<void>? _clearing;

  /// Calls at once share one question: the plugin keeps only the last one it
  /// was asked while it copies, and never answers the one before.
  @override
  Future<void> clear() => _clearing ??= _clear().whenComplete(() {
    _clearing = null;
  });

  Future<void> _clear() async {
    final Object? gone;
    try {
      gone = await _channel.invokeMethod<Object?>('clear');
    } on PlatformException {
      throw const LostPickDataException();
    } on MissingPluginException {
      throw const LostPickDataException();
    }
    if (gone != true) throw const LostPickDataException();
  }
}

/// The implementation where the picker keeps nothing (iOS, where its copies
/// are only in the temporary directory, ADR 0044).
final class NoLostPickData implements LostPickData {
  /// Creates the implementation.
  const new();

  @override
  Future<void> clear() async {}
}

/// The app's [LostPickData]; tests override it.
@Riverpod(keepAlive: true)
LostPickData lostPickData(Ref ref) => LostPickData.forPlatform();

/// Deletes what an earlier pick left, once per start. It never fails: the next
/// start and the wipe try again. It completes only once the plugin copies no
/// file of a lost pick any more, which the next pick waits for (ADR 0050).
@Riverpod(keepAlive: true)
Future<void> lostPickSweep(Ref ref) async {
  try {
    await ref.watch(lostPickDataProvider).clear();
  } on LostPickDataException {
    // See above.
  }
}
