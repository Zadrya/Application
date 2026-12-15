// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:meta/meta.dart';

/// The password attempts of one encrypted file: three before going back to
/// file selection (docs/SPEC.md, Import flow, step 2). Only a password that
/// does not open the file uses one
/// (docs/adr/0048-import-detection-and-reading.md). It never holds a
/// password.
@immutable
final class PasswordAttempts {
  /// A file just picked: all [allowed] attempts are left.
  const new() : this._(allowed);

  const new _(this.remaining);

  /// How many wrong passwords a file takes.
  static const allowed = 3;

  /// How many are left.
  final int remaining;

  /// Whether the file can no longer be tried.
  bool get exhausted => remaining == 0;

  /// The attempts after a wrong password. Throws a [StateError] when none
  /// was left.
  PasswordAttempts afterWrongPassword() {
    if (exhausted) throw StateError('no password attempts left');
    return PasswordAttempts._(remaining - 1);
  }
}
