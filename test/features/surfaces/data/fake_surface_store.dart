// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:zadrya/features/surfaces/data/surface_store.dart';
import 'package:zadrya/features/surfaces/domain/surface_content.dart';

/// The shared file, in memory. It outlives the ports of one run, as the file
/// outlives a process.
final class FakeSurfaceStore implements SurfaceStore {
  /// What the file holds; null when there is none.
  SurfaceContent? stored;

  /// Whether [delete] finds that the file is out of reach for good.
  bool outOfReach = false;

  /// Whether [widgets] says if there is a file, as on Android.
  bool tellsFile = false;

  /// Whether a widget goes on showing the last drawing.
  bool notDrawn = false;

  /// The answer of [widgets].
  WidgetPresence presence = WidgetPresence.installed;

  /// The name of each call, in order.
  final calls = <String>[];

  /// The calls that fail, with what they throw. A failed write leaves no file,
  /// as in the app; any other failure leaves what is [stored].
  final failing = <String, SurfaceStoreFailure>{};

  /// Whether a failed write leaves the file before it, as one that did not
  /// start does ([SurfaceStoreFailure.notRecorded]).
  bool keepsFileOnFailedWrite = false;

  /// Called at the start of each call, with its name: a test makes it wait,
  /// or throw.
  Future<void>? Function(String call)? onCall;

  Future<void> _called(String call) async {
    calls.add(call);
    await onCall?.call(call);
    if (failing[call] case final failure?) {
      if (call == 'write' && !keepsFileOnFailedWrite) stored = null;
      throw SurfaceStoreException(failure);
    }
  }

  @override
  Future<void> write(SurfaceContent content) async {
    await _called('write');
    stored = content;
    if (notDrawn) {
      throw const SurfaceStoreException(SurfaceStoreFailure.notDrawn);
    }
  }

  @override
  Future<void> protect() => _called('protect');

  @override
  Future<SurfaceDeletion> delete() async {
    await _called('delete');
    if (outOfReach) return SurfaceDeletion.outOfReach;
    stored = null;
    return notDrawn ? SurfaceDeletion.notDrawn : SurfaceDeletion.done;
  }

  @override
  Future<SurfaceDeletion> deleteOld() async {
    await _called('deleteOld');
    if (!outOfReach) stored = null;
    if (outOfReach) return SurfaceDeletion.outOfReach;
    return notDrawn ? SurfaceDeletion.notDrawn : SurfaceDeletion.done;
  }

  @override
  Future<SurfacePresence> widgets() async {
    await _called('widgets');
    return (widgets: presence, hasFile: tellsFile ? stored != null : null);
  }
}
