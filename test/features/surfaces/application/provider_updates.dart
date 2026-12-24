// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:zadrya/core/database/app_database.dart';

/// How long the updates are counted.
const updateWindow = Duration(milliseconds: 1500);

/// More updates than a failing read and its retries (after 200, 600 and
/// 1400 ms) give in [updateWindow] over a few providers, and far fewer than
/// a loop: thousands.
const maxUpdates = 100;

/// Counts the updates of every provider, without listening to any, which
/// would change what is tested.
final class ProviderUpdates extends ProviderObserver {
  int _count = 0;

  @override
  void didUpdateProvider(
    ProviderObserverContext context,
    Object? previousValue,
    Object? newValue,
  ) => _count++;

  /// The number of updates in the next [time].
  Future<int> during(Duration time) async {
    _count = 0;
    await Future<void>.delayed(time);
    return _count;
  }
}

/// Makes every read of [table] fail, its rows kept.
Future<void> hideTable(AppDatabase db, String table) =>
    db.customStatement('ALTER TABLE $table RENAME TO hidden_$table');

/// Undoes [hideTable].
Future<void> showTable(AppDatabase db, String table) =>
    db.customStatement('ALTER TABLE hidden_$table RENAME TO $table');
