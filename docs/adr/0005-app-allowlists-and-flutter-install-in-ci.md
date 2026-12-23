# 5. App permission and dependency allowlists, and Flutter in CI

- Status: accepted
- Date: 2026-11-21

## Context

The spec asks for a pinned permission list and a network dependency check in CI, and for actions pinned by SHA. Three details are not covered:

- Flutter's template declares `INTERNET` in the debug manifest, because the Flutter tool talks to a debug app over a socket. The release app must not have it (the dataset download is optional and not built yet).
- Flutter now ships its Material library as the `material_ui` package (Flutter 3.47 or later), outside the SDK, and `flutter create` depends on it. It is not in the spec's stack table.
- `subosito/flutter-action` uses `actions/cache` internally by tag, not by SHA, so the organization's pinning policy cannot be met through it.

## Decision

- `tool/permissions.allowed` has scopes. An `android-debug` entry is allowed in the merged debug manifest only; the merged release manifest is also checked and accepts only `android` entries. `INTERNET` is the only `android-debug` entry.
- `material_ui` is allowed as a framework companion: it is Flutter's own Material library, published by the Flutter team, with no networking. `cupertino_icons` from the template is removed.
- CI installs Flutter with `tool/install-flutter.sh` from the official archive, verified against a SHA-256 pinned in `tool/flutter-sdk.lock`, and caches it with `actions/cache` pinned by SHA. The script also disables Flutter and Dart analytics on the runner.

## Consequences

- Moving `INTERNET` into the main manifest (for the dataset download) fails CI until the allowlist gets an `android` entry in a reviewed pull request. ADR 0046 made that change: `INTERNET` is now an `android` entry, and no `android-debug` entry is left.
- A Flutter upgrade needs two changes in the same commit: `.fvmrc` and the archive hashes in `tool/flutter-sdk.lock`.
- Every other Flutter-team package outside the SDK still needs its own line in `tool/dependencies.allowed`.

## License metadata exceptions for pub packages

GitHub's dependency graph reports the license of several pub packages as a lowercase id (`apache-2.0`, `bsd-3-clause`), which `actions/dependency-review-action` rejects as invalid SPDX, or reports no license at all (`fake_async`, `matcher`, `freezed_annotation`, `http_multi_server`). The `licenses` check therefore failed on packages whose real licenses are on the allowlist. The policy stays the same: Application's `.github/workflows/licenses.yml` lists only these packages in `allow-dependencies-licenses`, after reading each LICENSE file by hand. The other three repositories have no pub dependencies and keep the file without the list.

All files were read in the local pub cache, `~/.pub-cache/hosted/pub.dev/<package>-<version>/LICENSE`, with the version resolved in `pubspec.lock`. "BSD-3-Clause" means the standard three-clause text: retain the notice in source, reproduce it in binary distributions, and no endorsement by the named authors, followed by the usual disclaimer, with nothing added. "Apache-2.0" means the full text of the Apache License, Version 2.0, January 2004. "MIT" means the standard MIT permission notice and disclaimer, with nothing added (some files start with the title "MIT License"). "BSD-2-Clause" means the BSD-3-Clause text above without the endorsement clause. Differences in the name of the copyright holder in the BSD endorsement clause (for example "Google Inc." or "Google LLC") do not change the license.

| Package | Version | License found in LICENSE | Copyright line |
| --- | --- | --- | --- |
| analyzer | 14.7.0 | BSD-3-Clause | 2013, the Dart project authors |
| analyzer_buffer | 0.3.4 | MIT | 2025 Remi Rousselet |
| android_file_picker | 2.4.1 | MIT | (c) 2018 Miguel Ruivo |
| build | 5.0.0 | BSD-3-Clause | 2016, the Dart project authors |
| build_config | 1.4.0 | BSD-3-Clause | 2017, the Dart project authors |
| build_daemon | 4.1.7 | BSD-3-Clause | 2019, the Dart project authors |
| built_collection | 6.0.0 | BSD-3-Clause | 2015, Google Inc. |
| built_value | 8.13.1 | BSD-3-Clause | 2015, Google Inc. |
| charcode | 1.4.0 | BSD-3-Clause | 2014, the Dart project authors |
| cli_util | 0.6.1 | BSD-3-Clause | 2015, the Dart project authors |
| clock | 1.1.3 | Apache-2.0 | none (only the appendix placeholder `Copyright [yyyy] [name of copyright owner]`) |
| code_assets | 2.2.0 | BSD-3-Clause | 2025, the Dart project authors |
| cross_file | 0.3.5+5 | BSD-3-Clause | 2013 The Flutter Authors |
| crypto | 3.0.8 | BSD-3-Clause | 2015, the Dart project authors |
| cryptography | 2.9.0 | Apache-2.0 (terms and conditions only, without the appendix) | none |
| cupertino_ui | 1.1.7 | BSD-3-Clause | 2013 The Flutter Authors |
| dart_style | 3.1.14 | BSD-3-Clause | 2014, the Dart project authors |
| dbus | 0.8.1 | MPL-2.0 | none in LICENSE (Mozilla Public License 2.0 text, no "Incompatible With Secondary Licenses" notice) |
| drift | 2.36.0 | MIT | 2021 Simon Binder |
| drift_dev | 2.36.0 | MIT | 2021 Simon Binder |
| equatable | 3.0.0 | MIT | 2026 Felix Angelov |
| fake_async | 1.3.3 | Apache-2.0 | none (only the appendix placeholder `Copyright [yyyy] [name of copyright owner]`) |
| _fe_analyzer_shared | 111.0.0 | BSD-3-Clause | 2019, the Dart project authors |
| file_picker | 13.6.3 | MIT | (c) 2018 Miguel Ruivo |
| file_picker_darwin | 2.7.0 | MIT | (c) 2018 Miguel Ruivo |
| file_picker_linux | 2.1.0 | MIT | (c) 2018 Miguel Ruivo |
| file_picker_platform_interface | 4.5.0 | MIT | (c) 2018 Miguel Ruivo |
| file_picker_web | 4.4.0 | MIT | (c) 2018 Miguel Ruivo |
| fl_chart | 1.3.2 | MIT | 2022 Flutter 4 Fun |
| flutter_local_notifications | 23.2.0 | BSD-3-Clause | 2018 Michael Bui |
| flutter_local_notifications_linux | 9.0.0 | BSD-3-Clause | 2018 Michael Bui |
| flutter_local_notifications_platform_interface | 13.0.0 | BSD-3-Clause | 2020 Michael Bui |
| flutter_local_notifications_web | 2.1.1 | BSD-3-Clause | 2020 Michael Bui |
| flutter_local_notifications_windows | 4.1.0 | BSD-3-Clause | 2024 Michael Bui |
| flutter_riverpod | 3.5.0 | MIT | 2020 Remi Rousselet |
| flutter_secure_storage | 11.2.0 | BSD-3-Clause | 2017 German Saprykin |
| flutter_secure_storage_darwin | 0.4.3 | BSD-3-Clause | 2025 Julian Steenbakker |
| flutter_secure_storage_linux | 3.0.3 | BSD-3-Clause | 2017 German Saprykin |
| flutter_secure_storage_platform_interface | 2.1.1 | BSD-3-Clause | 2017 German Saprykin |
| freezed_annotation | 3.1.0 | MIT | 2020 Remi Rousselet |
| glob | 2.2.0 | BSD-3-Clause | 2014, the Dart project authors |
| go_router | 18.1.4 | BSD-3-Clause | 2013 The Flutter Authors |
| hooks | 2.2.0 | BSD-3-Clause | 2025, the Dart project authors |
| http | 1.7.0 | BSD-3-Clause (byte for byte the LICENSE of pub_semver 2.2.1) | 2014, the Dart project authors |
| http_multi_server | 3.2.3 | BSD-3-Clause | 2014, the Dart project authors |
| io | 1.1.0 | BSD-3-Clause | 2017, the Dart project authors |
| jni | 1.2.1 | BSD-3-Clause | 2022, the Dart project authors |
| jni_flutter | 1.1.0 | BSD-3-Clause | 2026, the Dart project authors |
| listen | 1.0.1 | BSD-3-Clause | 2013 The Flutter Authors |
| matcher | 0.12.20 | BSD-3-Clause | 2014, the Dart project authors |
| material_color_utilities | 0.13.0 | Apache-2.0 | 2021 Google LLC (in the appendix) |
| material_ui | 1.12.0 | BSD-3-Clause | 2013 The Flutter Authors |
| mime | 2.1.0 | BSD-3-Clause | 2015, the Dart project authors |
| native_toolchain_c | 0.19.6 | BSD-3-Clause | 2023, the Dart project authors |
| objective_c | 9.6.4 | BSD-3-Clause | 2024, the Dart project authors |
| petitparser | 7.3.0 | MIT | (c) 2006-2026 Lukas Renggli |
| platform | 3.2.0 | BSD-3-Clause | 2017, the Dart project authors |
| pool | 1.5.3 | BSD-3-Clause | 2014, the Dart project authors |
| process | 5.0.6 | BSD-3-Clause | 2013, the Dart project authors |
| pub_semver | 2.2.1 | BSD-3-Clause | 2014, the Dart project authors |
| pubspec_parse | 1.7.0 | BSD-3-Clause | 2018, the Dart project authors |
| recase | 4.1.0 | BSD-2-Clause | 2017 Keith Elliott |
| record_use | 1.1.1 | BSD-3-Clause | 2024, the Dart project authors |
| riverpod | 3.5.0 | MIT | 2020 Remi Rousselet |
| riverpod_analyzer_utils | 1.0.0 | MIT | 2023 Remi Rousselet |
| riverpod_annotation | 4.0.8 | MIT | 2020 Remi Rousselet |
| shelf | 1.4.3 | BSD-3-Clause | 2014, the Dart project authors |
| source_gen | 4.3.1 | BSD-3-Clause | 2015, the Dart project authors |
| source_helper | 1.4.0 | Apache-2.0 | none (only the appendix placeholder `Copyright [yyyy] [name of copyright owner]`) |
| sqlite3 | 3.9.3 | MIT | 2020 Simon Binder |
| sqlparser | 0.46.0 | MIT | 2019 Simon Binder |
| stack_trace | 1.12.2 | BSD-3-Clause | 2014, the Dart project authors |
| stream_transform | 2.1.2 | BSD-3-Clause | 2017, the Dart project authors |
| test_api | 0.7.14 | BSD-3-Clause | 2018, the Dart project authors |
| timezone | 0.11.2 | BSD-2-Clause | 2014, timezone project authors |
| url_launcher_android | 6.3.35 | BSD-3-Clause | 2013 The Flutter Authors |
| url_launcher_ios | 6.4.2 | BSD-3-Clause | 2013 The Flutter Authors |
| url_launcher_linux | 3.2.3 | BSD-3-Clause | 2013 The Flutter Authors |
| url_launcher_macos | 3.2.6 | BSD-3-Clause | 2013 The Flutter Authors |
| vector_math | 2.4.3 | BSD-3-Clause | 2013 The Flutter Authors |
| vm_service | 15.4.0 | BSD-3-Clause | 2015, the Dart project authors |
| web | 1.1.2 | BSD-3-Clause | 2023, the Dart project authors |
| webdriver | 3.2.0 | Apache-2.0 | 2013 Google LLC (in the appendix) |
| win32 | 6.4.0 | BSD-3-Clause | (c) 2024, Halil Durmus |
| windows_file_picker | 2.2.0 | MIT | (c) 2018 Miguel Ruivo |
| xml | 7.2.0 | MIT | (c) 2006-2026 Lukas Renggli |
| yaml | 3.1.4 | MIT | 2014, the Dart project authors |
| yaml_edit | 2.2.4 | BSD-3-Clause | 2020, the Dart project authors |

Why they are GPL-3.0 compatible:

- BSD-3-Clause is a permissive license the FSF lists as compatible with the GNU GPL: its conditions (keep the notice and disclaimer, no endorsement) add nothing the GPL forbids.
- Apache-2.0 is compatible with GPL-3.0 (not with GPL-2.0): the FSF lists it as compatible with version 3, whose patent and additional-terms provisions accommodate Apache's patent clause.
- BSD-2-Clause is the same permissive license without the endorsement clause, also listed by the FSF as compatible with the GNU GPL.
- MIT (the Expat license) is a permissive license the FSF lists as compatible with the GNU GPL: its only condition, keeping the notice and the permission text, adds nothing the GPL forbids.
- MPL-2.0 is compatible with GPL-3.0-or-later through its section 3.3 (Secondary Licenses), unless the code carries the "Incompatible With Secondary Licenses" notice of Exhibit B; dbus 0.8.1 carries none (its LICENSE and sources were searched). MPL-2.0 is file-level copyleft: the dbus files keep their license, and dbus serves only the Linux file picker, which the Android and iOS app never compiles.

All these ids are already on the `allow-licenses` list of the workflow; the exception only corrects metadata.

Rules:

- Every new entry in `allow-dependencies-licenses` needs the same verification in the pull request that adds it: package, version, license found in its LICENSE file, where it was read, and why it is GPL-3.0 compatible, added to the table above. The `reviewer` agent checks it.
- The action matches these entries by name only and ignores any version (`purlsMatch` in its `src/purl.ts`), so versionless purls are used and the exception covers every version. A pull request that changes the resolved version of a listed package must read its LICENSE again and update the table.
- That rule is enforced mechanically: `tool/license-exceptions.lock` pins each excepted package's version and the SHA-256 of its LICENSE, and `tool/check-license-pins.sh` (in `make test`, the `test` job) fails when `pubspec.lock` resolves another version, the LICENSE hash differs, or the pin list and the workflow's list differ.
