# 68. Licenses and attributions

- Status: accepted (decided under the owner's delegated autonomy, 2026-12-12)
- Date: 2026-12-26

## Context

The spec asks for `DATA_LICENSES.md` and "a licenses screen" (docs/SPEC.md, "Attribution"). Until now Settings opened Flutter's license page with one sentence about the dataset (ADR 0029). Flutter fills that page with the licenses of the engine and of every Dart package, and with the app's own `LICENSE`. It does not know what comes from elsewhere: the prebuilt SQLite library (ADR 0010), the libraries that Gradle adds to the Android app, the parts of the Java library that desugaring adds, and the Material icons.

## Decision

### The screen

"Licenses" in Settings opens a screen of the app (`LicensesScreen`), with four parts:

- **Zadrya**: the copyright, GPL-3.0-or-later, that there is no warranty, and where the source code is, with the name of the tag that the installed version has once it is shared. The license asks for these when the app is given as a file.
- **Substance data**: the version of the dataset in use, its two licenses, each with its address (CC BY-SA 4.0 and, for the selection and arrangement of the base file, also GPL-3.0-or-later; Zadrya/Data ADR 9), that it was changed, and each source of its `attribution` list with its license and address. A downloaded dataset is credited with its own list. When the dataset cannot be read, the sentence that Settings has stays.
- **Guides and curves**: what they adapt and what was changed (ADR 0028, ADR 0017).
- **Fonts, packages and libraries**: opens Flutter's page with every license text.

Addresses are shown like those of the guides: in full, and opened only after a confirmation.

### What Flutter does not list

`lib/core/licenses/component_licenses.dart` adds these to Flutter's page, with the texts of `assets/licenses/`:

| Component | License | How it was found |
| --- | --- | --- |
| SQLite3 Multiple Ciphers 2.7.1, with SQLite 3.54.1 | MIT, and the notices of what it contains: libaegis (MIT), libsodium (ISC), Argon2 (CC0 or Apache-2.0), SHA-2 (BSD-3-Clause), and code in the public domain | The versions in the library that `sqlite3` 3.9.3 downloads, its symbols, and the source of that version. Its optional extensions are not compiled in |
| Material Icons | Apache-2.0 | `uses-material-design` in `pubspec.yaml` |
| AndroidX, Kotlin, coroutines, serialization, Gson, Tink, ReLinker and small annotation libraries | Apache-2.0 | `releaseRuntimeClasspath` of the app, and the license in the Maven metadata of each |
| Protocol Buffers | BSD-3-Clause | A copy inside Tink |
| `desugar_jdk_libs` 2.1.4 | GPL-2.0 with the Classpath exception | `coreLibraryDesugaring` in `android/app/build.gradle.kts` |

The Android libraries are listed on Android only. None of the files has a `NOTICE` that Apache-2.0 would ask to pass on.

None of these licenses asks for more than its text and notices. GPL-2.0 alone could not be combined with GPL-3.0, but the Classpath exception allows it: a program that only links the library may be given under its own license. The list names where its source is all the same. For the app itself GPL-3.0 asks for the source code of the exact version, so a shared file needs its tag in the public repository (docs/releasing-android.md).

### Not medical advice

The notice of every substance page (ADR 0037) now begins with "Not medical advice", as the spec asks for the first launch, the substance pages and Settings.

## Consequences

- A test ties the SQLite notices to the version of the `sqlite3` package: an update fails it until someone reads the notices again.
- Nothing notices a library that Gradle adds later. After a change of the plugins, compare `./gradlew :app:dependencies --configuration releaseRuntimeClasspath` with the list.
- The terms of the base file's selection were decided in Zadrya/Data ADR 9 on 2026-11-28: the dataset is `CC-BY-SA-4.0 AND GPL-3.0-or-later`, and whoever shares it must meet both.
- That some text may descend from a CC BY-NC-SA source stays a known risk, which the owner accepted on 2026-11-20 (the same ADR). Such text is removed in a new dataset version on a takedown request or when that origin is confirmed.
- This amends ADR 0029 ("Export, import, wipe and licenses") and completes ADR 0010.
