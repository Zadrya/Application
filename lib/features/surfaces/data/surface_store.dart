// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:zadrya/features/surfaces/domain/surface_content.dart';
import 'package:zadrya/features/surfaces/domain/surface_content_codec.dart';

part 'surface_store.g.dart';

/// Why the shared file is not as it was asked to be.
///
/// The iOS handler (`ios/Runner/SurfaceStore.swift`) sends the same names as
/// [PlatformException.code].
enum SurfaceStoreFailure {
  /// This build has no directory to share with its widgets: nothing was
  /// written, and nothing is there.
  noContainer,

  /// The directory could not be excluded from backups (ADR 0012): nothing was
  /// written, and nothing is left there.
  notExcluded,

  /// The file could not be written: nothing is left there, not even the
  /// content before.
  writeFailed,

  /// Something could not be deleted, and may still be there.
  deleteFailed,

  /// The platform did not answer as expected: something may be there.
  unavailable,
}

/// The shared file could not be written, protected or deleted. It carries
/// nothing of the content, nor of the platform's error.
final class SurfaceStoreException implements Exception {
  /// Creates the error.
  const new(this.failure);

  /// What went wrong.
  final SurfaceStoreFailure failure;

  @override
  String toString() => 'SurfaceStoreException(${failure.name})';
}

/// Whether the user has a widget of the app on a screen.
enum WidgetPresence {
  /// At least one.
  installed,

  /// None: there must be no file.
  none,

  /// The system did not say. It is never read as [none] or as [installed].
  unknown,
}

/// The one file the app shares with its widgets, outside the encrypted
/// database (docs/adr/0057-ios-widget-extension.md).
///
/// It decides nothing: whoever writes must first meet the conditions of ADR
/// 0053 (Conditions for storing it), above all that a widget is installed.
abstract interface class SurfaceStore {
  /// The implementation for [platform] (default: the current one). Only iOS
  /// has widgets today.
  factory forPlatform([TargetPlatform? platform]) =>
      (platform ?? defaultTargetPlatform) == TargetPlatform.iOS
      ? MethodChannelSurfaceStore()
      : const NoSurfaceStore();

  /// Replaces the file with [content], in a directory excluded from backups,
  /// and has the widgets drawn again. Throws a [SurfaceStoreException].
  Future<void> write(SurfaceContent content);

  /// Excludes the directory from backups again, if there is one; every start
  /// calls it (ADR 0012). A directory that cannot be excluded is deleted, and
  /// a [SurfaceStoreException] is thrown only when that fails too.
  Future<void> protect();

  /// Deletes the file and its directory, and has the widgets drawn again.
  /// Throws a [SurfaceStoreException] when something may be left; a build
  /// without a container has nothing to delete, which is no failure.
  Future<void> delete();

  /// Whether a widget is installed. Never throws.
  Future<WidgetPresence> widgets();
}

/// The iOS implementation, over the `io.github.zadrya.app/surfaces` channel.
final class MethodChannelSurfaceStore implements SurfaceStore {
  /// Creates the implementation. [_timeout] is how long [widgets] waits.
  new({this._timeout = const Duration(seconds: 10)});

  /// The name of the platform channel, shared with the Swift handler.
  static const channelName = 'io.github.zadrya.app/surfaces';

  static const _channel = MethodChannel(channelName);

  final Duration _timeout;

  @override
  Future<void> write(SurfaceContent content) =>
      _call('write', encodeSurfaceContent(content));

  @override
  Future<void> protect() => _call('protect');

  @override
  Future<void> delete() => _call('delete');

  @override
  Future<WidgetPresence> widgets() async {
    try {
      final name = await _channel
          .invokeMethod<Object?>('widgets')
          .timeout(_timeout);
      return WidgetPresence.values.asNameMap()[name] ?? WidgetPresence.unknown;
    } on Exception {
      return WidgetPresence.unknown;
    }
  }

  Future<void> _call(String method, [Uint8List? bytes]) async {
    final Object? done;
    try {
      done = await _channel.invokeMethod<Object?>(method, bytes);
    } on PlatformException catch (error) {
      throw SurfaceStoreException(
        SurfaceStoreFailure.values.asNameMap()[error.code] ??
            SurfaceStoreFailure.unavailable,
      );
    } on MissingPluginException {
      throw const SurfaceStoreException(SurfaceStoreFailure.unavailable);
    }
    if (done != true) {
      throw const SurfaceStoreException(SurfaceStoreFailure.unavailable);
    }
  }
}

/// The implementation where the app has no widgets yet (Android): there is
/// nothing to protect or delete, and nothing can be written.
final class NoSurfaceStore implements SurfaceStore {
  /// Creates the implementation.
  const new();

  @override
  Future<void> write(SurfaceContent content) async =>
      throw const SurfaceStoreException(SurfaceStoreFailure.noContainer);

  @override
  Future<void> protect() async {}

  @override
  Future<void> delete() async {}

  @override
  Future<WidgetPresence> widgets() async => WidgetPresence.none;
}

/// The app's [SurfaceStore]; tests override it.
@Riverpod(keepAlive: true)
SurfaceStore surfaceStore(Ref ref) => SurfaceStore.forPlatform();
