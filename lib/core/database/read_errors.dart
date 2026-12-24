// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:zadrya/core/database/app_database.dart';

/// How long a listener stays paused after an error before the pause reaches
/// the database: longer than any rebuild, which pauses for a frame at most.
const errorPause = Duration(seconds: 1);

/// [source], a Drift query stream of [database], without the immediate read
/// that Drift does when a listener resumes after an error.
///
/// Drift keeps the last rows for a listener that resumes, but not an error:
/// it reads again. Riverpod pauses what a provider watches while that
/// provider is built again, so an error that rebuilds its only watcher would
/// be read again at once, fail again and rebuild it again, without end
/// (docs/adr/0026-journal-data-layer.md, Amendment 2026-12-24).
///
/// So a pause that follows an error reaches [source] only after [errorPause].
/// A change of the table is read at once, as always, and Riverpod's own
/// retries, which wait longer each time, are new listeners.
///
/// It ends when [database] closes, also while its listener is paused
/// ([AppDatabase.close]).
Stream<T> keepReadErrors<T>(AppDatabase database, Stream<T> source) =>
    Stream.multi((listener) {
      var failed = false;
      Timer? pause;
      late final StreamSubscription<T> subscription;
      late final void Function() leave;

      void onData(T data) {
        failed = false;
        listener.add(data);
        if (pause != null) {
          pause!.cancel();
          pause = null;
          subscription.pause();
        }
      }

      subscription = source.listen(
        onData,
        onError: (Object error, StackTrace stackTrace) {
          failed = true;
          listener.addError(error, stackTrace);
        },
        onDone: listener.close,
      );
      leave = database.endOnClose(() {
        leave();
        pause?.cancel();
        unawaited(subscription.cancel());
        unawaited(listener.close());
      });
      listener
        ..onPause = () {
          if (!failed) return subscription.pause();
          pause = Timer(errorPause, () {
            pause = null;
            subscription.pause();
          });
        }
        ..onResume = () {
          if (pause == null) return subscription.resume();
          pause!.cancel();
          pause = null;
        }
        ..onCancel = () {
          leave();
          pause?.cancel();
          return subscription.cancel();
        };
    }, isBroadcast: true);
