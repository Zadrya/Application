// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:go_router/go_router.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:zadrya/navigation/routes.dart';

part 'router.g.dart';

/// The app's router: the typed routes of [AppShellRoute], starting on the
/// Journal tab. Kept alive for the whole app, disposed with its container.
@Riverpod(keepAlive: true)
GoRouter router(Ref ref) {
  final router = GoRouter(
    initialLocation: const JournalRoute().location,
    routes: $appRoutes,
  );
  ref.onDispose(router.dispose);
  return router;
}
