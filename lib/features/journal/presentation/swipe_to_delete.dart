// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter/gestures.dart' show kMinFlingVelocity;
import 'package:material_ui/material_ui.dart';

/// A card that is deleted by swiping it towards the start of the line (to the
/// left, where text runs to the right) and letting go past half its width
/// (docs/adr/0035-journal-list.md, "Swipe to delete").
///
/// Only how far it was moved counts. `Dismissible` also takes a short fast
/// swipe, and nothing is asked here, so a slip of the finger would delete.
/// Anything else springs back: a shorter swipe, one flung back, and one that
/// the system interrupts.
class SwipeToDelete extends StatefulWidget {
  /// Creates the card around [child].
  const new({required this.onDelete, required this.child, super.key});

  /// Called once the card is out of sight, also when it is not in the tree any
  /// more by then: letting go was the decision.
  final VoidCallback onDelete;

  /// The card, with the margin of [margin] above it.
  final Widget child;

  /// The margin of the cards of the list, which the background keeps free.
  static const margin = EdgeInsets.only(top: 8);

  /// How long the card takes to leave, and then its place to close.
  static const step = Duration(milliseconds: 150);

  @override
  State<SwipeToDelete> createState() => _SwipeToDeleteState();
}

class _SwipeToDeleteState extends State<SwipeToDelete>
    with TickerProviderStateMixin {
  /// How far the card has moved, as a part of its width.
  late final _moved = AnimationController(
    vsync: this,
    duration: SwipeToDelete.step,
  );

  /// How much of its height is left.
  late final _height = AnimationController(
    vsync: this,
    duration: SwipeToDelete.step,
    value: 1,
  );
  bool _interrupted = false;
  bool _leaving = false;

  @override
  void dispose() {
    _moved.dispose();
    _height.dispose();
    super.dispose();
  }

  /// [dx], positive towards the start.
  double _towardsStart(double dx) =>
      Directionality.of(context) == TextDirection.ltr ? -dx : dx;

  void _update(DragUpdateDetails details) {
    if (_leaving) return;
    _moved.value += _towardsStart(details.primaryDelta!) / context.size!.width;
  }

  void _end(DragEndDetails details) {
    if (_leaving) return;
    final flungBack =
        _towardsStart(details.primaryVelocity!) < -kMinFlingVelocity;
    final reduced = MediaQuery.disableAnimationsOf(context);
    if (_moved.value <= 0.5 || flungBack || _interrupted) {
      if (reduced) {
        _moved.value = 0;
      } else {
        _moved.reverse();
      }
      return;
    }
    setState(() => _leaving = true);
    final delete = widget.onDelete;
    if (reduced) {
      delete();
      return;
    }
    // Always as long, however far the card is already.
    _moved.animateTo(1, duration: SwipeToDelete.step);
    // Timers and not the end of the animations: those stop while another
    // screen covers this one.
    Timer(SwipeToDelete.step, () {
      if (mounted) _height.reverse();
    });
    Timer(SwipeToDelete.step * 2, delete);
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([_moved, _height]),
      builder: (_, child) => ClipRect(
        // Only while it moves: a card at rest has a shadow.
        clipBehavior: _moved.value == 0 ? Clip.none : Clip.hardEdge,
        child: Align(heightFactor: _height.value, child: child),
      ),
      child: Listener(
        onPointerDown: (_) => _interrupted = false,
        // The drag ends as if the finger had been lifted.
        onPointerCancel: (_) => _interrupted = true,
        child: GestureDetector(
          onHorizontalDragStart: (_) => _moved.stop(),
          onHorizontalDragUpdate: _update,
          onHorizontalDragEnd: _end,
          // The card says it in an action of its own.
          excludeFromSemantics: true,
          child: Stack(
            children: [
              Positioned.fill(
                child: AnimatedBuilder(
                  animation: _moved,
                  builder: (_, _) => _moved.value == 0
                      ? const SizedBox.shrink()
                      : _Background(isPast: _moved.value > 0.5),
                ),
              ),
              SlideTransition(
                textDirection: Directionality.of(context),
                position: _moved.drive(
                  Tween(begin: Offset.zero, end: const Offset(-1, 0)),
                ),
                // It is as good as deleted: a tap must not open it.
                child: IgnorePointer(ignoring: _leaving, child: widget.child),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// What the card uncovers. The bin is filled and larger once letting go
/// deletes, so the color is not the only cue.
class _Background extends StatelessWidget {
  const new({required this.isPast});

  final bool isPast;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      margin: SwipeToDelete.margin,
      elevation: 0,
      color: scheme.errorContainer,
      child: Align(
        alignment: AlignmentDirectional.centerEnd,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Icon(
            isPast ? Icons.delete : Icons.delete_outline,
            size: isPast ? 32 : 24,
            color: scheme.onErrorContainer,
          ),
        ),
      ),
    );
  }
}
