// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:material_ui/material_ui.dart';

/// A button as wide as its page, whose label stays centered and off the border
/// when large text gives it several lines.
class WrappingButton extends StatelessWidget {
  /// A filled button.
  const new(
    this.label, {
    required this.onPressed,
    this.icon,
    this.backgroundColor,
    this.foregroundColor,
    super.key,
  }) : _outlined = false;

  /// An outlined button.
  const new outlined(this.label, {required this.onPressed, super.key})
    : _outlined = true,
      icon = null,
      backgroundColor = null,
      foregroundColor = null;

  /// What it does.
  final String label;

  /// Called when it is pressed; null disables it.
  final VoidCallback? onPressed;

  /// An icon before the label.
  final IconData? icon;

  /// Its color, when not the usual one.
  final Color? backgroundColor;

  /// The color of its label and icon on [backgroundColor].
  final Color? foregroundColor;

  final bool _outlined;

  /// The usual padding has no vertical part, and shrinks as the text grows.
  static const _padding = EdgeInsets.symmetric(horizontal: 24, vertical: 8);

  @override
  Widget build(BuildContext context) {
    final text = Text(label, textAlign: TextAlign.center);
    return _outlined
        ? OutlinedButton(
            style: OutlinedButton.styleFrom(padding: _padding),
            onPressed: onPressed,
            child: text,
          )
        : FilledButton.icon(
            style: FilledButton.styleFrom(
              padding: _padding,
              backgroundColor: backgroundColor,
              foregroundColor: foregroundColor,
            ),
            onPressed: onPressed,
            icon: icon == null ? null : Icon(icon),
            label: text,
          );
  }
}
