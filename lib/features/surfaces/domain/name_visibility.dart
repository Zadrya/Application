// SPDX-License-Identifier: GPL-3.0-or-later

/// What reading the setting that hides substance names gave
/// (docs/adr/0052-substance-names-outside-the-app.md).
enum HideNamesReading {
  /// Nothing is stored: the user never chose.
  absent,

  /// Stored as false: the user shows the names.
  off,

  /// Stored as true: the user hides the names.
  on,

  /// Something is stored that is neither.
  invalid,

  /// The setting could not be read, or has not been read yet.
  unread,
}

/// Whether substance names may be shown outside the app: on the Lock Screen,
/// in widgets, notifications and Live Activities.
///
/// It fails closed: they may only when [reading] is certain that the user
/// did not hide them. When they may not, neither may a title, route, dose,
/// companion or color (docs/adr/0052-substance-names-outside-the-app.md).
bool mayShowSubstanceNames(HideNamesReading reading) => switch (reading) {
  HideNamesReading.absent || HideNamesReading.off => true,
  HideNamesReading.on ||
  HideNamesReading.invalid ||
  HideNamesReading.unread => false,
};
