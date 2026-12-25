// SPDX-License-Identifier: GPL-3.0-or-later

/// When the live display (the iOS Live Activity, the Android ongoing
/// notification) starts, changes and ends (docs/adr/0062-live-display.md).
library;

import 'package:meta/meta.dart';
import 'package:zadrya/features/surfaces/domain/live_display_record.dart';
import 'package:zadrya/features/surfaces/domain/surface_content.dart';

/// What the system says about the live display.
enum LiveDisplayState {
  /// This device, or this version of the app, has none.
  unsupported,

  /// The user does not let the app show one, in the system's settings.
  notAllowed,

  /// It is on show.
  onShow,

  /// None is on show, and the system does not say why.
  nothing,

  /// None is on show: the user ended the last one by hand.
  endedByUser,

  /// The system ended it, and not the user: it lived too long, the phone
  /// restarted or the app was updated. It may still be seen, but it does not
  /// change any more.
  endedBySystem,

  /// The system did not answer. It is never read as any of the others.
  unknown,
}

/// What the user answered to the question about the live display.
enum LiveDisplayWish {
  /// To show it.
  yes,

  /// Not to show it: whatever was ended by hand before is forgotten.
  no,

  /// Nothing, or something that cannot be read or understood. It shows nothing
  /// either, and forgets nothing.
  none,

  /// It has not been read yet.
  unread,
}

/// What the live display holds, as far as this process knows.
@immutable
sealed class LiveDisplayHeld {
  const new();
}

/// An earlier process may have left one, or a call failed: it may hold
/// anything, a name included.
final class HeldUnknown extends LiveDisplayHeld {
  /// Creates the state.
  const new();
}

/// There is none.
final class HeldNothing extends LiveDisplayHeld {
  /// Creates the state.
  const new();
}

/// It holds [content].
final class HeldContent extends LiveDisplayHeld {
  /// Creates the state.
  const new(this.content);

  /// What was given to the system last.
  final ActiveContent content;
}

/// What to do with the live display.
@immutable
sealed class LiveDisplayStep {
  const new();
}

/// Nothing.
final class KeepDisplay extends LiveDisplayStep {
  /// Creates the step.
  const new();
}

/// End it, and take it off the screen at once.
final class EndDisplay extends LiveDisplayStep {
  /// Creates the step.
  const new();
}

/// Start one with [content], in the place of any other: the first of an
/// experience, or one with a new life.
final class StartDisplay extends LiveDisplayStep {
  /// Creates the step.
  const new(this.content);

  /// What to show.
  final ActiveContent content;
}

/// Show [content] in the one that is on show.
final class UpdateDisplay extends LiveDisplayStep {
  /// Creates the step.
  const new(this.content);

  /// What to show.
  final ActiveContent content;
}

/// The step, and what is remembered whether it succeeds or not.
typedef LiveDisplayPlan = ({LiveDisplayStep step, LiveDisplayRecord record});

/// How much of the longest life of a display has to be gone before it is
/// renewed: one eighth, an hour on iOS, so that opening the app often does not
/// start one after another.
const _renewalShare = 8;

/// The step that brings the live display up to date at [now].
///
/// [wish] is what the user answered. [namesVisible] is null until the setting
/// that hides names has been read. A [content] of null has not been read yet,
/// which is never "nothing active": what is on show stays, except that one with
/// a name that is hidden now loses it at once, and one past its end goes.
///
/// [state] is what the system says, [held] what this process gave it, and
/// [record] what is remembered. A display that is gone before its end, and
/// before its [maxLife] (null when it has none), was ended by hand: it stays
/// away until a dose later than the one it was about.
///
/// One only starts while the app [isInForeground], as iOS demands.
LiveDisplayPlan liveDisplayPlanFor({
  required DateTime now,
  required LiveDisplayWish wish,
  required bool? namesVisible,
  required SurfaceContent? content,
  required LiveDisplayState state,
  required LiveDisplayHeld held,
  required LiveDisplayRecord record,
  required Duration? maxLife,
  required bool isInForeground,
}) {
  if (state == LiveDisplayState.unsupported) {
    return (step: const KeepDisplay(), record: record);
  }
  // Something may be on the screen.
  final mayShow = switch (state) {
    LiveDisplayState.onShow || LiveDisplayState.endedBySystem => true,
    LiveDisplayState.unknown => held is! HeldNothing,
    _ => false,
  };
  final endIfAny = mayShow ? const EndDisplay() : const KeepDisplay();
  if (wish == LiveDisplayWish.no) {
    // Asked for again, it starts again, also after one was ended by hand. The
    // system says that it was until the next end.
    return (
      step: state == LiveDisplayState.endedByUser
          ? const EndDisplay()
          : endIfAny,
      record: LiveDisplayRecord(shown: mayShow ? record.shown : null),
    );
  }
  final noted = _noted(now, state, record, maxLife);
  LiveDisplayPlan plan(LiveDisplayStep step) => (step: step, record: noted);
  if (state == LiveDisplayState.notAllowed) return plan(const KeepDisplay());
  if (wish == LiveDisplayWish.none) return plan(endIfAny);

  final isHidden = namesVisible == false;
  final heldContent = held is HeldContent ? held.content : null;
  final shown = record.shown;
  // What is on the screen may have a name that is hidden now.
  final mayTell =
      isHidden &&
      (heldContent == null
          ? shown?.isNamed ?? true
          : heldContent is ActiveWithNames);
  // A content with a name can only be older than the setting.
  final isStale = isHidden && content is ActiveWithNames;
  final next = wish == LiveDisplayWish.unread || namesVisible == null || isStale
      ? null
      : content?.visibleAt(now);
  switch (next) {
    case null:
      final end = heldContent?.showUntil ?? shown?.showUntil;
      if (end != null && !now.isBefore(end)) return plan(endIfAny);
      if (!mayShow || !mayTell) return plan(const KeepDisplay());
      return plan(
        state == LiveDisplayState.onShow && heldContent is ActiveWithNames
            ? UpdateDisplay(heldContent.withoutNames)
            : const EndDisplay(),
      );
    case NothingActive():
      return plan(endIfAny);
    case ActiveContent():
      if (noted.endedFor case final ended?
          when !next.lastTakenAt.isAfter(ended)) {
        return plan(endIfAny);
      }
      if (state == LiveDisplayState.onShow) {
        if (isInForeground && _isRenewalDue(now, next, shown, maxLife)) {
          return plan(StartDisplay(next));
        }
        return plan(
          next == heldContent ? const KeepDisplay() : UpdateDisplay(next),
        );
      }
      if (state != LiveDisplayState.unknown && isInForeground) {
        return plan(StartDisplay(next));
      }
      // Nothing can be put right now: what is wrong, or may tell, goes.
      final isWrong = heldContent != null && next != heldContent;
      return plan(isWrong || mayTell ? endIfAny : const KeepDisplay());
  }
}

/// [record] with what [state] says of the display it remembers.
LiveDisplayRecord _noted(
  DateTime now,
  LiveDisplayState state,
  LiveDisplayRecord record,
  Duration? maxLife,
) {
  final shown = record.shown;
  // No dose that was taken is later than now: the clock was wrong then.
  final before = switch (record.endedFor) {
    final ended? when ended.isAfter(now) => null,
    final ended => ended,
  };
  DateTime endedFor(ShownDisplay shown) {
    final last = shown.lastTakenAt.isAfter(now) ? now : shown.lastTakenAt;
    return before == null || last.isAfter(before) ? last : before;
  }

  switch (state) {
    case LiveDisplayState.endedByUser:
      return LiveDisplayRecord(
        endedFor: shown == null
            // Ended before the app could note what it was about.
            ? before ?? now
            : endedFor(shown),
      );
    case LiveDisplayState.nothing:
      final wasEnded =
          shown != null &&
          !now.isBefore(shown.startedAt) &&
          now.isBefore(shown.showUntil) &&
          (maxLife == null || now.isBefore(shown.startedAt.add(maxLife)));
      return LiveDisplayRecord(endedFor: wasEnded ? endedFor(shown) : before);
    case LiveDisplayState.notAllowed:
      return LiveDisplayRecord(endedFor: before);
    case LiveDisplayState.onShow ||
        LiveDisplayState.endedBySystem ||
        LiveDisplayState.unknown ||
        LiveDisplayState.unsupported:
      return LiveDisplayRecord(shown: shown, endedFor: before);
  }
}

/// Whether [next] would outlive the display on show, and enough of that life
/// is gone. One whose start is not known, or is later than [now], is renewed.
bool _isRenewalDue(
  DateTime now,
  ActiveContent next,
  ShownDisplay? shown,
  Duration? maxLife,
) {
  if (maxLife == null) return false;
  if (shown == null || now.isBefore(shown.startedAt)) return true;
  return next.showUntil.isAfter(shown.startedAt.add(maxLife)) &&
      !now.isBefore(shown.startedAt.add(maxLife ~/ _renewalShare));
}
