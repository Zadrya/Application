// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/services.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'app_icon.g.dart';

/// The icons of the app (docs/adr/0059-app-icons.md). The names are shared
/// with the native code of both systems and with `tool/render-icons.py`.
enum AppIcon {
  /// The one the app is installed with.
  main,

  /// The sun over a light sky.
  light,

  /// The sun over a blue sky.
  blue,

  /// A dark sun over a golden sky.
  gold;

  /// Its picture for the screens, drawn from the same source as the icon.
  String get picture => 'assets/app_icon/$name.png';
}

/// The system refused to change the icon, or did not say which one is in use.
/// It carries nothing of the platform error.
final class AppIconException implements Exception {
  /// Creates the failure.
  const new();

  @override
  String toString() => 'AppIconException()';
}

/// Reads and changes the icon of the app. The system keeps the choice, and is
/// the only one asked: the app stores nothing (ADR 0059).
abstract interface class AppIconSwitcher {
  /// The icon in use, or null where the system cannot change it. Throws an
  /// [AppIconException] when it does not say.
  Future<AppIcon?> current();

  /// Asks the system for [icon], and answers with the one it reports
  /// afterwards. On Android the app may be closed before that. Throws an
  /// [AppIconException] when the system refuses.
  Future<AppIcon> choose(AppIcon icon);
}

/// The implementation over the `io.github.zadrya.app/app_icon` channel,
/// answered in `AppIcons.kt` and `AppIconSwitcher.swift`.
final class MethodChannelAppIconSwitcher implements AppIconSwitcher {
  /// Creates the implementation over the app's channel.
  const new();

  /// The name of the platform channel, shared with the native handlers.
  static const channelName = 'io.github.zadrya.app/app_icon';

  static const _channel = MethodChannel(channelName);

  @override
  Future<AppIcon?> current() async {
    try {
      return _iconOf(await _channel.invokeMethod<Object?>('current'));
    } on MissingPluginException {
      // How the native side says that this system cannot do it.
      return null;
    } on PlatformException {
      throw const AppIconException();
    }
  }

  @override
  Future<AppIcon> choose(AppIcon icon) async {
    try {
      return _iconOf(await _channel.invokeMethod<Object?>('choose', icon.name));
    } on MissingPluginException {
      throw const AppIconException();
    } on PlatformException {
      throw const AppIconException();
    }
  }

  static AppIcon _iconOf(Object? name) =>
      AppIcon.values.asNameMap()[name] ?? (throw const AppIconException());
}

/// The app's [AppIconSwitcher]; tests override it.
@Riverpod(keepAlive: true)
AppIconSwitcher appIconSwitcher(Ref ref) =>
    const MethodChannelAppIconSwitcher();
