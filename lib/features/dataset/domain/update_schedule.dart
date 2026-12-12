// SPDX-License-Identifier: GPL-3.0-or-later

/// The shortest time between two start-up dataset checks (docs/SPEC.md,
/// "Confirmed defaults": maximum dataset check frequency, every 7 days).
const updateCheckInterval = Duration(days: 7);

/// Whether the start-up dataset check is due at [now], when the last check
/// was at [lastCheckAt], or never when it is null
/// (docs/adr/0046-dataset-update-flow.md).
///
/// It is due when the app never checked, or once [updateCheckInterval] or
/// more has passed. Time is measured between instants, so a change of zone
/// or daylight saving time changes nothing. A [lastCheckAt] after [now]
/// means the clock was set back (or was wrong when the check was recorded):
/// that counts as due, so a wrong clock can never stop the checks for good.
///
/// This only says when the optional start-up check may run; it never runs
/// one while automatic checks are off.
bool isCheckDue(DateTime? lastCheckAt, DateTime now) {
  if (lastCheckAt == null || lastCheckAt.isAfter(now)) return true;
  return now.difference(lastCheckAt) >= updateCheckInterval;
}
