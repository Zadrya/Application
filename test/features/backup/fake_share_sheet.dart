// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';
import 'dart:typed_data';

import 'package:zadrya/features/backup/data/share_sheet.dart';

/// A share sheet that keeps what it was given, read while the staging file
/// exists, and answers [outcome] or throws [failure].
final class FakeShareSheet implements ShareSheet {
  /// What the sheet answers.
  ShareOutcome outcome = ShareOutcome.shared;

  /// What it throws instead, if set.
  Object? failure;

  /// Awaited while the sheet is "open", if set.
  Future<void> Function()? whileOpen;

  /// The files shared so far.
  final List<({File file, String mimeType, Uint8List bytes})> shared = [];

  @override
  Future<ShareOutcome> share(File file, {required String mimeType}) async {
    shared.add((file: file, mimeType: mimeType, bytes: file.readAsBytesSync()));
    await whileOpen?.call();
    if (failure case final failure?) {
      Error.throwWithStackTrace(failure, StackTrace.current);
    }
    return outcome;
  }
}
