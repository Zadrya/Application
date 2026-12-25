// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:zadrya/core/platform/app_icon.dart';

/// The icon a system keeps, in memory.
final class FakeAppIconSwitcher implements AppIconSwitcher {
  /// Creates it with [icon] in use, or with null for a system that cannot
  /// change it.
  new([this.icon = AppIcon.main]);

  /// The icon in use.
  AppIcon? icon;

  /// Whether [current] fails.
  bool readFails = false;

  /// Whether [choose] fails and changes nothing.
  bool refuses = false;

  /// Whether [choose] answers without having changed anything.
  bool ignores = false;

  /// While set, [choose] waits for it before it does anything.
  Completer<void>? choosing;

  /// Whether [choose] never answers, although it changed the icon.
  bool neverAnswers = false;

  /// Called once [choose] changed the icon: a test throws here to end the
  /// process.
  void Function()? onChanged;

  /// What was asked for, in order.
  final List<AppIcon> chosen = [];

  @override
  Future<AppIcon?> current() async {
    if (readFails) throw const AppIconException();
    return icon;
  }

  @override
  Future<AppIcon> choose(AppIcon wanted) async {
    chosen.add(wanted);
    await choosing?.future;
    if (refuses || icon == null) throw const AppIconException();
    if (!ignores) icon = wanted;
    onChanged?.call();
    if (neverAnswers) await Completer<void>().future;
    return icon!;
  }
}
