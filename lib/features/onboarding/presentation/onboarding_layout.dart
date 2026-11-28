// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:material_ui/material_ui.dart';

/// The frame of the first-launch screens: a scrolling column with a 24 dp
/// margin, at most 560 dp wide, so the content stays readable at 200 % text
/// and on a tablet in compatibility mode.
class OnboardingLayout extends StatelessWidget {
  /// Creates the frame around [children].
  const new({required this.children, super.key});

  /// The content, top to bottom.
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            // Every child is built, not only the visible ones, so screen
            // readers can reach the whole screen and nothing is lazily left
            // out at 200 % text.
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: children,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A screen heading, announced as a heading by screen readers.
class OnboardingHeading extends StatelessWidget {
  /// Creates the heading.
  const new(this.text, {super.key});

  /// The localized heading.
  final String text;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      header: true,
      child: Text(text, style: Theme.of(context).textTheme.headlineMedium),
    );
  }
}

/// The style of the main buttons: full width and at least 48 dp tall.
final ButtonStyle onboardingButtonStyle = ButtonStyle(
  minimumSize: WidgetStateProperty.all(const Size.fromHeight(48)),
  padding: WidgetStateProperty.all(
    const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
  ),
);
