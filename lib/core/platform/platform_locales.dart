// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/widgets.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'platform_locales.g.dart';

/// The device's locales, in order of preference, updated when the user
/// changes them. Reading `PlatformDispatcher.locales` in `build` creates no
/// dependency, and the app's own locale may stay the same (en-US to en-GB
/// both resolve to English), so a widget that depends on the region (the
/// calendar's week start) watches this instead.
@Riverpod(keepAlive: true)
class PlatformLocales extends _$PlatformLocales with WidgetsBindingObserver {
  @override
  List<Locale> build() {
    final binding = WidgetsBinding.instance..addObserver(this);
    ref.onDispose(() => binding.removeObserver(this));
    return binding.platformDispatcher.locales;
  }

  @override
  void didChangeLocales(List<Locale>? locales) {
    state = locales ?? WidgetsBinding.instance.platformDispatcher.locales;
  }
}
