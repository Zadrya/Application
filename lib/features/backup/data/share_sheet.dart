// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

/// What the system said when the share sheet closed.
enum ShareOutcome {
  /// A target was chosen (Android) or finished (iOS).
  shared,

  /// Nothing was chosen.
  dismissed,

  /// The system does not say.
  unknown,
}

/// The share sheet could not be opened. It carries no text of the platform
/// error, which holds the file's path.
final class ShareSheetException implements Exception {
  /// Creates the failure.
  const new({this.diskFull = false});

  /// Whether the plugin's copy of the file did not fit on the device.
  final bool diskFull;

  @override
  String toString() => 'ShareSheetException(diskFull: $diskFull)';
}

/// The system share sheet, the only way an export leaves the app
/// (docs/adr/0044-export-and-import-files.md).
abstract interface class ShareSheet {
  /// Shares [file] alone, never with a text or a link (ADR 0044), and
  /// returns once the sheet closed. Throws a [ShareSheetException].
  Future<ShareOutcome> share(File file, {required String mimeType});
}

/// The share sheet through share_plus.
final class SharePlusSheet implements ShareSheet {
  /// Creates the sheet.
  const new();

  @override
  Future<ShareOutcome> share(File file, {required String mimeType}) async {
    final ShareResult result;
    try {
      result = await SharePlus.instance.share(
        ShareParams(files: [XFile(file.path, mimeType: mimeType)]),
      );
    } on PlatformException catch (error) {
      // Android's copy for the other app (ADR 0044) can fill the device.
      throw ShareSheetException(
        diskFull: error.message?.contains('ENOSPC') ?? false,
      );
    } on MissingPluginException {
      throw const ShareSheetException();
    }
    return switch (result.status) {
      ShareResultStatus.success => ShareOutcome.shared,
      ShareResultStatus.dismissed => ShareOutcome.dismissed,
      ShareResultStatus.unavailable => ShareOutcome.unknown,
    };
  }
}
