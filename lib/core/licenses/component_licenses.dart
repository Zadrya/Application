// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Where the license texts of the components are.
const _directory = 'assets/licenses';

/// Components that are in the app on every platform and that Flutter does not
/// list by itself, by their license asset
/// (docs/adr/0068-licenses-and-attributions.md).
const Map<String, List<String>> bundledComponents = {
  '$_directory/LICENSE.sqlite3mc.txt': ['SQLite3 Multiple Ciphers', 'SQLite'],
  '$_directory/LICENSE.apache-2.0.txt': ['Material Icons'],
};

/// The libraries that Gradle adds to the Android app, by their license asset.
/// This is the `releaseRuntimeClasspath` of the app by project, each license as
/// its Maven metadata or its own files give it; the Flutter engine and its
/// embedding are in Flutter's own list.
const Map<String, List<String>> androidComponents = {
  '$_directory/LICENSE.apache-2.0.txt': [
    'AndroidX',
    'Error Prone annotations',
    'Gson',
    'Guava ListenableFuture',
    'JetBrains annotations',
    'JSpecify',
    'JSR 305 annotations',
    'Kotlin standard library',
    'kotlinx.coroutines',
    'kotlinx.serialization',
    'ReLinker',
    'Tink',
  ],
  '$_directory/LICENSE.desugar_jdk_libs.txt': [_desugaring],
  '$_directory/LICENSE.protobuf.txt': ['Protocol Buffers (in Tink)'],
};

const _desugaring = 'Java library parts (desugar_jdk_libs)';

/// What a license asks to be said next to its text.
const Map<String, String> _notes = {
  'JSR 305 annotations':
      'Contains annotations by Brian Goetz, copyright 2005, under the '
      'Creative Commons Attribution License 2.5: '
      'https://creativecommons.org/licenses/by/2.5/',
  _desugaring:
      'Parts of the Java library, from OpenJDK and changed by Google. The '
      'source code is at https://github.com/google/desugar_jdk_libs',
};

/// The license entries of the components of [platform], read from [bundle].
Stream<LicenseEntry> componentLicenses(
  AssetBundle bundle,
  TargetPlatform platform,
) async* {
  for (final components in [
    bundledComponents,
    if (platform == TargetPlatform.android) androidComponents,
  ]) {
    for (final MapEntry(key: asset, value: names) in components.entries) {
      final text = await bundle.loadString(asset);
      final plain = [
        for (final name in names)
          if (!_notes.containsKey(name)) name,
      ];
      if (plain.isNotEmpty) yield LicenseEntryWithLineBreaks(plain, text);
      for (final name in names) {
        if (_notes[name] case final note?) {
          yield LicenseEntryWithLineBreaks([name], '$note\n\n$text');
        }
      }
    }
  }
}

/// Adds [componentLicenses] to the [LicenseRegistry]. Call once, before
/// `runApp`.
void registerComponentLicenses([AssetBundle? bundle]) {
  LicenseRegistry.addLicense(
    () => componentLicenses(bundle ?? rootBundle, defaultTargetPlatform),
  );
}
