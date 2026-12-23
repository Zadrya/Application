// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/features/onboarding/application/app_database_provider.dart';
import 'package:zadrya/features/reminders/application/reminder_providers.dart';
import 'package:zadrya/features/reminders/domain/reminder.dart';

import '../../journal/data/journal_test_support.dart';

void main() {
  test('the stream follows what the repository writes', () async {
    final db = openTestDatabase();
    addTearDown(db.close);
    final container = ProviderContainer(
      overrides: [appDatabaseProvider.overrideWithValue(db)],
    );
    addTearDown(container.dispose);
    final reads = container.listen(remindersProvider, (_, _) {});
    expect((await container.read(remindersProvider.future)).items, isEmpty);

    final redose = await container
        .read(reminderRepositoryProvider)
        .create((id) => RedoseAlert(id: id));
    await pumpEventQueue();
    expect(reads.read().value?.items, [redose]);
  });
}
