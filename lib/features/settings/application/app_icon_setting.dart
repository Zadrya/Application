// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:zadrya/core/platform/app_icon.dart';

export 'package:zadrya/core/platform/app_icon.dart' show AppIcon;

part 'app_icon_setting.g.dart';

/// The icon in use, as the system reports it, or null where it cannot be
/// changed (docs/adr/0059-app-icons.md, "Choosing an icon").
@riverpod
class AppIconInUse extends _$AppIconInUse {
  @override
  Future<AppIcon?> build() => ref.watch(appIconSwitcherProvider).current();

  /// Asks the system for [icon]; the state is then what it reports. Answers
  /// whether it is the one in use.
  Future<bool> choose(AppIcon icon) async {
    final switcher = ref.read(appIconSwitcherProvider);
    AsyncValue<AppIcon?> now;
    try {
      now = AsyncData(await switcher.choose(icon));
    } on AppIconException {
      now = await AsyncValue.guard(switcher.current);
    }
    if (ref.mounted) state = now;
    return !now.hasError && now.value == icon;
  }
}
