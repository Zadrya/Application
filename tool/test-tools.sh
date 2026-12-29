#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Tests for the check scripts in tool/. Each case runs a script inside a
# temporary copy of the files it reads and compares the exit status.
set -uo pipefail

tool_dir="$(cd "$(dirname "$0")" && pwd)"
repo_dir="$(dirname "$tool_dir")"
# Git exports GIT_DIR and GIT_INDEX_FILE to hooks: clear them so the fixture
# repositories below never touch the real one (see CLAUDE.md).
local_git_vars="$(git rev-parse --local-env-vars)"
# shellcheck disable=SC2086
unset $local_git_vars
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
failures=0

# expect <name> <expected status> <directory> <command...>
expect() {
  local name="$1" expected="$2" dir="$3"
  shift 3
  local status=0
  (cd "$dir" && "$@") >"$work/out" 2>&1 || status=$?
  if [[ "$status" -eq "$expected" ]]; then
    echo "ok: $name"
  else
    echo "FAIL: $name (expected $expected, got $status)"
    sed 's/^/    /' "$work/out"
    failures=$((failures + 1))
  fi
}

# because <text>: the output of the previous case must contain this text, so a
# case cannot pass by failing for an unrelated reason
because() {
  if ! grep -qF -- "$1" "$work/out"; then
    echo "FAIL:   ... but not because of '$1'"
    sed 's/^/    /' "$work/out"
    failures=$((failures + 1))
  fi
}

# fresh <name>: an empty directory for one case
fresh() {
  rm -rf "${work:?}/$1"
  mkdir -p "$work/$1"
  echo "$work/$1"
}

# --- check-coverage.sh -------------------------------------------------------

coverage="$tool_dir/check-coverage.sh"

dir="$(fresh coverage-empty)"
mkdir -p "$dir/lib/core"
touch "$dir/lib/app.dart" "$dir/lib/core/theme.dart"
expect "coverage: passes with no domain or data files" 0 "$dir" "$coverage" missing.info 95 85

dir="$(fresh coverage-gated)"
mkdir -p "$dir/lib/features/journal/domain" "$dir/lib/features/journal/data" "$dir/lib/features/journal/presentation"
touch "$dir/lib/features/journal/domain/dose.dart" "$dir/lib/features/journal/data/repo.dart" \
  "$dir/lib/features/journal/domain/dose.g.dart" "$dir/lib/features/journal/presentation/screen.dart"
lcov_record() { # <file> <hit lines> <missed lines>
  echo "SF:$1"
  local i
  for ((i = 1; i <= $2; i++)); do echo "DA:$i,1"; done
  for ((i = 1; i <= $3; i++)); do echo "DA:$((10000 + i)),0"; done
  echo "end_of_record"
}
{
  lcov_record lib/features/journal/domain/dose.dart 19 1
  lcov_record "$dir/lib/features/journal/data/repo.dart" 17 3
  lcov_record lib/features/journal/presentation/screen.dart 0 50
  lcov_record lib/features/journal/domain/dose.g.dart 0 50
} >"$dir/high.info"
expect "coverage: 95 % in domain and 85 % in data pass, other layers ignored" 0 "$dir" "$coverage" high.info 95 85
because "19 of 20 lines in domain (95.0 %)"
{
  lcov_record lib/features/journal/domain/dose.dart 9 1
  lcov_record lib/features/journal/data/repo.dart 17 3
} >"$dir/domain-low.info"
expect "coverage: 90 % in domain fails a domain minimum of 95 %" 1 "$dir" "$coverage" domain-low.info 95 85
because "lib/features/journal/domain/dose.dart (90.0 %)"
{
  lcov_record lib/features/journal/domain/dose.dart 20 0
  lcov_record lib/features/journal/data/repo.dart 8 2
} >"$dir/data-low.info"
expect "coverage: 80 % in data fails although both layers together reach 85 %" 1 "$dir" "$coverage" data-low.info 95 85
because "coverage of data is below the minimum"
{
  lcov_record lib/features/journal/domain/dose.dart 19 1
  printf 'SF:lib/features/journal/domain/dose.dart\nDA:10001,1\nDA:1,1\nend_of_record\n'
  lcov_record lib/features/journal/data/repo.dart 17 3
} >"$dir/twice.info"
expect "coverage: a file in two records counts each line once" 0 "$dir" "$coverage" twice.info 100 85
because "20 of 20 lines in domain (100.0 %)"
{
  lcov_record lib/features/journal/domain/dose.dart 1899 101
  lcov_record lib/features/journal/data/repo.dart 17 3
} >"$dir/rounded.info"
expect "coverage: a layer below its minimum never shows the minimum" 1 "$dir" "$coverage" rounded.info 95 85
because "(94.9 %), minimum 95 %"
lcov_record lib/features/journal/domain/dose.dart 10 0 >"$dir/partial.info"
expect "coverage: a gated file no test loads fails" 1 "$dir" "$coverage" partial.info 95 85
expect "coverage: a missing lcov.info is an error" 2 "$dir" "$coverage" missing.info 95 85
expect "coverage: an invalid domain minimum is an error" 2 "$dir" "$coverage" high.info 95.5 85
expect "coverage: an invalid data minimum is an error" 2 "$dir" "$coverage" high.info 95 101
expect "coverage: a missing minimum is an error" 2 "$dir" "$coverage" high.info 85

dir="$(fresh coverage-sorted)"
mkdir -p "$dir/lib/features/b/domain" "$dir/lib/features/a/domain"
touch "$dir/lib/features/b/domain/z.dart" "$dir/lib/features/a/domain/a.dart" "$dir/lib/features/a/domain/m.dart"
{
  lcov_record lib/features/b/domain/z.dart 1 1
  lcov_record lib/features/a/domain/m.dart 2 0
} >"$dir/sorted.info"
expect "coverage: missing files are listed in order" 1 "$dir" "$coverage" sorted.info 95 85
because "error: lib/features/a/domain/a.dart is not loaded by any test"
lcov_record lib/features/a/domain/a.dart 1 1 >>"$dir/sorted.info"
expect "coverage: the files below the minimum are listed in order" 1 "$dir" "$coverage" sorted.info 95 85
if ! awk '/a\/domain\/a.dart \(/ { a = NR } /b\/domain\/z.dart \(/ { z = NR } END { exit !(a && z && a < z) }' "$work/out"; then
  echo "FAIL:   ... but the files below the minimum are not sorted"
  sed 's/^/    /' "$work/out"
  failures=$((failures + 1))
fi

# --- check-domain-purity.sh --------------------------------------------------

purity="$tool_dir/check-domain-purity.sh"

expect "purity: the repository's domain passes" 0 "$repo_dir" "$purity"

# purity_fixture <name> <import line>: a package whose one domain file has
# that line next to allowed imports, and a presentation file that may use
# Flutter
purity_fixture() {
  local dir
  dir="$(fresh "$1")"
  mkdir -p "$dir/lib/features/journal/domain/models" "$dir/lib/features/journal/data" \
    "$dir/lib/features/journal/presentation"
  printf 'name: zadrya\n' >"$dir/pubspec.yaml"
  cat >"$dir/lib/features/journal/domain/models/dose.dart" <<DART
import 'dart:math';
import 'package:meta/meta.dart';
import "package:zadrya/features/dataset/domain/models/route.dart";
export '../grouping.dart' show group;
part 'dose.g.dart';
$2
DART
  printf "import 'package:flutter/widgets.dart';\n" >"$dir/lib/features/journal/presentation/screen.dart"
  echo "$dir"
}

dir="$(purity_fixture purity-ok "import 'package:timezone/timezone.dart';
import 'package:timezone/data/latest.dart' as data;
@Deprecated('kept') // an annotation and a comment
/* a block /* nested */ comment */ export 'models/../route.dart';
void f() { final part = 'package:flutter/widgets.dart'; }")"
printf "part of 'dose.dart';\n" >"$dir/lib/features/journal/domain/models/dose.g.dart"
expect "purity: allowed libraries, packages, domain files and parts pass" 0 "$dir" "$purity"
dir="$(purity_fixture purity-after "@Deprecated('kept') // an annotation and a comment
/* a block /* nested */ comment */ export 'models/../route.dart';
import 'dart:io';")"
expect "purity: reading goes on past annotations and comments" 1 "$dir" "$purity"
because "dose.dart:8"
for line in "import 'package:flutter/foundation.dart';" "import 'package:material_ui/material_ui.dart';" \
  "import 'dart:ui';" "import 'dart:io' show File;" "import 'package:http/http.dart';" \
  "import r'dart:io';" "import '''dart:io''';" "import 'dart:math'; import 'dart:io';" \
  $'import\n    \'dart:io\';' "/* comment */ import 'dart:isolate';" "@pragma('x') import 'dart:ffi';" \
  "import 'package:timezone/standalone.dart';" "import 'package:timezone/src/env.dart';" \
  "import 'package:freezed_annotation/freezed_annotation.dart';" "import 'file:///etc/x.dart';"; do
  dir="$(purity_fixture purity-bad "$line")"
  expect "purity: ${line//$'\n'/ } fails" 1 "$dir" "$purity"
  because "dose.dart:6"
done
for line in "import 'package:zadrya/core/database/tables.dart';" \
  "import 'package:zadrya/features/journal/domain/../../../core/database/tables.dart';" \
  "import '../../data/repository.dart';"; do
  dir="$(purity_fixture purity-outside "$line")"
  expect "purity: $line fails" 1 "$dir" "$purity"
  because "outside the domain layer"
done
for line in "import 'route.dart' if (dart.library.io) 'io.dart';" \
  "export 'route.dart' if (dart.tool.dart2wasm) 'wasm.dart';" \
  $'import \'route.dart\'\n    if (dart.library.js_interop) \'web.dart\';'; do
  dir="$(purity_fixture purity-conditional "$line")"
  expect "purity: a conditional directive fails (${line//$'\n'/ })" 1 "$dir" "$purity"
  because "conditional"
done
for line in "import 'dart:\${x}';" "import 'dart:' 'io';" "import 'dart:\\x69o';" "import dartIo;" \
  "import 'dart:math'" "import 'dart:math;"; do
  dir="$(purity_fixture purity-unreadable "$line")"
  expect "purity: an unreadable directive fails ($line)" 1 "$dir" "$purity"
  because "cannot read the directives"
done

for line in "import '%2E%2E/%2E%2E/data/repository.dart';" \
  "import 'package:zadrya/features/journal/domain/%2E%2E/%2E%2E/%2E%2E/core/database/tables.dart';"; do
  dir="$(purity_fixture purity-percent "$line")"
  expect "purity: a percent-encoded URI fails ($line)" 1 "$dir" "$purity"
  because "percent-encoded"
done
for line in "@Foo<int>() import 'dart:io';" "@Foo<Map<String, List<int>>>.named() import 'dart:io';"; do
  dir="$(purity_fixture purity-generic "$line")"
  expect "purity: reading goes on past a generic annotation ($line)" 1 "$dir" "$purity"
  because "dose.dart:6"
done
dir="$(purity_fixture purity-script "")"
printf "#!/usr/bin/env dart\nimport 'dart:io';\n" >"$dir/lib/features/journal/domain/models/dose.dart"
expect "purity: reading goes on past a script tag" 1 "$dir" "$purity"
because "dose.dart:2"
dir="$(purity_fixture purity-bom "")"
printf "\357\273\277import 'dart:io';\n" >"$dir/lib/features/journal/domain/models/dose.dart"
expect "purity: reading goes on past a byte order mark" 1 "$dir" "$purity"
because "dose.dart:1"
dir="$(purity_fixture purity-late "class A {}
import 'dart:io';")"
expect "purity: a directive after the first declaration fails" 1 "$dir" "$purity"
because "import after the directives"

# --- check-permissions.sh ----------------------------------------------------

permissions="$tool_dir/check-permissions.sh"

manifest() { # <file> <permission...>
  {
    echo '<manifest xmlns:android="http://schemas.android.com/apk/res/android">'
    local name
    for name in "${@:2}"; do echo "    <uses-permission android:name=\"$name\" />"; done
    echo '    <application android:label="Zadrya" />'
    echo '</manifest>'
  } >"$1"
}
plist() { # <file> <key...>
  {
    echo '<plist version="1.0"><dict>'
    local key
    for key in "${@:2}"; do echo "<key>$key</key><string>why</string>"; done
    echo '<key>CFBundleName</key><string>zadrya</string>'
    echo '</dict></plist>'
  } >"$1"
}

dir="$(fresh permissions)"
mkdir -p "$dir/tool"
cp "$tool_dir/permissions.allowed" "$dir/tool/"
manifest "$dir/debug.xml" android.permission.INTERNET io.github.zadrya.app.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION
manifest "$dir/release.xml" io.github.zadrya.app.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION
plist "$dir/Info.plist"
expect "permissions: the current allowlist passes" 0 "$dir" "$permissions" debug.xml release.xml Info.plist

# The dataset download (ADR 0046) is declared in release too.
manifest "$dir/release-internet.xml" android.permission.INTERNET
expect "permissions: INTERNET is allowed in release" 0 "$dir" "$permissions" debug.xml release-internet.xml Info.plist

manifest "$dir/camera.xml" android.permission.INTERNET android.permission.CAMERA
expect "permissions: an added Android permission fails" 1 "$dir" "$permissions" camera.xml release.xml Info.plist
because "android.permission.CAMERA"
cat >"$dir/debug-only.allowed" <<'ALLOWED'
android-debug android.permission.INTERNET
android io.github.zadrya.app.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION
ALLOWED
expect "permissions: a debug-only permission passes in debug" 0 "$dir" "$permissions" debug.xml release.xml Info.plist debug-only.allowed
expect "permissions: a debug-only permission in release fails" 1 "$dir" "$permissions" debug.xml release-internet.xml Info.plist debug-only.allowed
because "release Android manifest declares"
cat >"$dir/multiline.xml" <<'XML'
<manifest xmlns:android="http://schemas.android.com/apk/res/android">
    <uses-permission-sdk-23
        android:name="android.permission.ACCESS_FINE_LOCATION"
        android:maxSdkVersion="34" />
</manifest>
XML
expect "permissions: a multi-line uses-permission-sdk-23 fails" 1 "$dir" "$permissions" debug.xml multiline.xml Info.plist
because "android.permission.ACCESS_FINE_LOCATION"
plist "$dir/camera.plist" NSCameraUsageDescription
expect "permissions: an added Info.plist privacy key fails" 1 "$dir" "$permissions" debug.xml release.xml camera.plist
because "NSCameraUsageDescription"
expect "permissions: a missing manifest is an error" 2 "$dir" "$permissions" missing.xml release.xml Info.plist

cat >"$dir/entity.xml" <<'XML'
<manifest xmlns:android="http://schemas.android.com/apk/res/android">
    <uses-permission android:name="android.permission.C&#65;MERA" />
</manifest>
XML
expect "permissions: a name written with an XML character reference fails" 1 "$dir" "$permissions" debug.xml entity.xml Info.plist
because "android.permission.CAMERA"
cat >"$dir/sdk-m.xml" <<'XML'
<manifest xmlns:android="http://schemas.android.com/apk/res/android">
    <uses-permission-sdk-m android:name="android.permission.RECORD_AUDIO" />
</manifest>
XML
expect "permissions: uses-permission-sdk-m fails" 1 "$dir" "$permissions" debug.xml sdk-m.xml Info.plist
because "android.permission.RECORD_AUDIO"
cat >"$dir/no-namespace.xml" <<'XML'
<manifest xmlns:android="http://schemas.android.com/apk/res/android">
    <uses-permission name="android.permission.READ_CONTACTS" />
</manifest>
XML
expect "permissions: a name without the android namespace fails" 1 "$dir" "$permissions" debug.xml no-namespace.xml Info.plist
because "android.permission.READ_CONTACTS"
cat >"$dir/commented.xml" <<'XML'
<manifest xmlns:android="http://schemas.android.com/apk/res/android">
    <!-- <uses-permission android:name="android.permission.CAMERA" /> -->
    <uses-permission android:name="io.github.zadrya.app.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION" />
</manifest>
XML
expect "permissions: a commented-out permission does not count" 0 "$dir" "$permissions" debug.xml commented.xml Info.plist
printf '<manifest><uses-permission android:name="x"></manifest>\n' >"$dir/broken.xml"
expect "permissions: a manifest that is not well-formed XML is an error" 2 "$dir" "$permissions" debug.xml broken.xml Info.plist

cat >"$dir/entity.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>NSCamera&#85;sageDescription</key><string>why</string>
</dict></plist>
PLIST
expect "permissions: an Info.plist key written with a character reference fails" 1 "$dir" "$permissions" debug.xml release.xml entity.plist
because "NSCameraUsageDescription"
python3 -I -c 'import plistlib, sys; plistlib.dump({"NSMicrophoneUsageDescription": "why"}, open(sys.argv[1], "wb"), fmt=plistlib.FMT_BINARY)' "$dir/binary.plist"
expect "permissions: a binary Info.plist is read" 1 "$dir" "$permissions" debug.xml release.xml binary.plist
because "NSMicrophoneUsageDescription"
python3 -I -c 'import plistlib, sys; plistlib.dump({"Nested": [{"NSContactsUsageDescription": "why"}]}, open(sys.argv[1], "wb"))' "$dir/nested.plist"
expect "permissions: a nested Info.plist privacy key fails" 1 "$dir" "$permissions" debug.xml release.xml nested.plist
because "NSContactsUsageDescription"
printf 'not a plist\n' >"$dir/broken.plist"
expect "permissions: an Info.plist that cannot be parsed is an error" 2 "$dir" "$permissions" debug.xml release.xml broken.plist
expect "permissions: the app's own Info.plist has no privacy key" 0 "$dir" "$permissions" debug.xml release.xml "$repo_dir/ios/Runner/Info.plist"

# The files that the Xcode project names (tool/ios_privacy_files.py), in a copy
# of the app's own ios/ folder for each case.
entitlements() { # <file> <Python dictionary>
  python3 -I -c 'import ast, plistlib, sys; plistlib.dump(ast.literal_eval(sys.argv[2]), open(sys.argv[1], "wb"))' "$1" "$2"
}
ios_case() { # a fresh copy of the project in $ios
  rm -rf "$dir/ios"
  mkdir -p "$dir/ios/Flutter"
  cp -R "$repo_dir/ios/Runner.xcodeproj" "$repo_dir/ios/ZadryaWidgets" "$dir/ios/"
  mkdir "$dir/ios/Runner"
  cp "$repo_dir/ios/Runner/Info.plist" "$repo_dir/ios/Runner/Runner.entitlements" "$dir/ios/Runner/"
  cp "$repo_dir/ios/Flutter/Debug.xcconfig" "$repo_dir/ios/Flutter/Release.xcconfig" "$dir/ios/Flutter/"
}
# setting <old> <new> [<count>]: changes the project file, or fails the case
setting() {
  python3 -I -c '
import sys
path, old, new, count = sys.argv[1:]
text = open(path).read()
assert old in text, old
open(path, "w").write(text.replace(old, new, int(count)))' "$dir/ios/Runner.xcodeproj/project.pbxproj" "$1" "$2" "${3:--1}" \
    || failures=$((failures + 1))
}
ios_check() { # <name> <expected status>
  expect "permissions: $1" "$2" "$dir" "$permissions" debug.xml release.xml ios
}
widget_entitlements="CODE_SIGN_ENTITLEMENTS = ZadryaWidgets/ZadryaWidgets.entitlements;"
widget_plist="INFOPLIST_FILE = ZadryaWidgets/Info.plist;"
group="com.apple.security.application-groups"
push="{'aps-environment': 'development'}"

ios_case
ios_check "the files of every iOS target of the app pass" 0
because "ios/Runner/Info.plist ok (0 entries)"
because "ios/Runner/Runner.entitlements ok (1 entries)"
because "ios/ZadryaWidgets/Info.plist ok (0 entries)"
because "ios/ZadryaWidgets/ZadryaWidgets.entitlements ok (1 entries)"
expect "permissions: a fifth argument is an error" 2 "$dir" "$permissions" debug.xml release.xml ios tool/permissions.allowed more

plist "$dir/ios/ZadryaWidgets/Info.plist" NSCameraUsageDescription
ios_check "a privacy key in an extension's Info.plist fails" 1
because "NSCameraUsageDescription"
ios_case
entitlements "$dir/ios/ZadryaWidgets/ZadryaWidgets.entitlements" "{'$group': ['group.io.github.zadrya.app', 'group.org.example']}"
ios_check "another app group fails" 1
because "$group=group.org.example"
entitlements "$dir/ios/ZadryaWidgets/ZadryaWidgets.entitlements" "{'com.apple.developer.healthkit': True, 'com.apple.developer.healthkit.access': []}"
ios_check "a boolean or empty entitlement fails" 1
because "com.apple.developer.healthkit=true"
because "com.apple.developer.healthkit.access=[]"
cp "$dir/broken.plist" "$dir/ios/ZadryaWidgets/ZadryaWidgets.entitlements"
ios_check "an entitlements file that cannot be parsed is an error" 2

# A file somewhere else, named by one configuration only.
for path in ZadryaWidgetsExtension.entitlements ZadryaWidgets/Sub/X.entitlements ZadryaWidgets/Widgets-entitlements.plist ZadryaWidgets/rights.txt; do
  ios_case
  mkdir -p "$dir/ios/ZadryaWidgets/Sub"
  entitlements "$dir/ios/$path" "$push"
  setting "$widget_entitlements" "CODE_SIGN_ENTITLEMENTS = \"$path\";" 1
  ios_check "an entitlement in $path fails" 1
  because "ios/$path declares entries"
  because "aps-environment=development"
done
for path in ZadryaWidgets/Info-Release.plist "ZadryaWidgets/My Info"; do
  ios_case
  plist "$dir/ios/$path" NSCameraUsageDescription
  setting "$widget_plist" "INFOPLIST_FILE = \"$path\";" 1
  ios_check "a privacy key in $path fails" 1
  because "ios/$path declares entries"
  because "NSCameraUsageDescription"
done
ios_case
cp "$dir/ios/ZadryaWidgets/Info.plist" "$dir/ios/ZadryaWidgets/Info-Release.plist"
setting "$widget_plist" "INFOPLIST_FILE = \"ZadryaWidgets/Info-Release.plist\";" 1
ios_check "a second Info.plist without a privacy key passes" 0
because "ios/ZadryaWidgets/Info-Release.plist ok"
ios_case
entitlements "$dir/ios/Device.entitlements" "$push"
setting "$widget_entitlements" "$widget_entitlements \"CODE_SIGN_ENTITLEMENTS[sdk=iphoneos*]\" = Device.entitlements;" 1
ios_check "an entitlement of one SDK only fails" 1
because "aps-environment=development"
ios_case
entitlements "$dir/ios/build.entitlements" "$push"
mkdir "$dir/ios/build"
mv "$dir/ios/build.entitlements" "$dir/ios/build/X.entitlements"
ios_check "an entitlements file in a generated folder does not count" 0
setting "$widget_entitlements" "CODE_SIGN_ENTITLEMENTS = build/X.entitlements;" 1
ios_check "but it does when a setting names it" 1
because "aps-environment=development"

# Entitlements files that no setting names.
for path in ZadryaWidgetsExtension.entitlements ZadryaWidgets/Sub/X.entitlements ZadryaWidgets/Widgets-entitlements.plist; do
  ios_case
  mkdir -p "$dir/ios/ZadryaWidgets/Sub"
  cp "$dir/ios/Runner/Runner.entitlements" "$dir/ios/$path"
  ios_check "$path, which no target names, fails" 1
  because "ios/$path: no target names this entitlements file"
done

# Values that cannot be followed.
ios_case
setting "$widget_entitlements" "CODE_SIGN_ENTITLEMENTS = ZadryaWidgets/Missing.entitlements;" 1
ios_check "a missing entitlements file fails" 1
because "names 'ZadryaWidgets/Missing.entitlements', which is not a file"
ios_case
setting "$widget_plist" "INFOPLIST_FILE = ZadryaWidgets/Missing.plist;" 1
ios_check "a missing Info.plist fails" 1
because "names 'ZadryaWidgets/Missing.plist', which is not a file"
ios_case
setting "$widget_entitlements" "CODE_SIGN_ENTITLEMENTS = \"\$(TARGET_NAME)/ZadryaWidgets.entitlements\";" 1
ios_check "a variable in the path fails" 1
because "must be a plain path"
ios_case
cp "$dir/ios/Runner/Runner.entitlements" "$dir/outside.entitlements"
setting "$widget_entitlements" "CODE_SIGN_ENTITLEMENTS = ../outside.entitlements;" 1
ios_check "an entitlements file outside ios/ fails" 1
because "outside ios"
for line in "CODE_SIGN_ENTITLEMENTS = Runner/Runner.entitlements" "INFOPLIST_FILE[sdk=iphoneos*] = Runner/Info.plist" "INFOPLIST_KEY_NSCameraUsageDescription = why"; do
  ios_case
  echo "$line" >>"$dir/ios/Flutter/Release.xcconfig"
  ios_check "$line in an .xcconfig fails" 1
  because "must be set in the project"
done
ios_case
echo '#include? "../../more.xcconfig"' >>"$dir/ios/Flutter/Release.xcconfig"
ios_check "an .xcconfig that includes one outside ios/ fails" 1
because "which is not checked"
for name in INFOPLIST_KEY_NSCameraUsageDescription '"INFOPLIST_KEY_NSCameraUsageDescription[sdk=iphoneos*]"' OTHER_CODE_SIGN_FLAGS; do
  ios_case
  setting "$widget_plist" "$widget_plist $name = why;" 1
  ios_check "$name in the project fails" 1
  because "can add a privacy key or an entitlement"
done
ios_case
setting "$widget_plist" "$widget_plist INFOPLIST_KEY_CFBundleDisplayName = Zadrya;" 1
ios_check "another INFOPLIST_KEY passes" 0
ios_case
echo '}' >>"$dir/ios/Runner.xcodeproj/project.pbxproj"
ios_check "a project that cannot be parsed is an error" 2
because "cannot be read"
rm -r "$dir/ios/Runner.xcodeproj"
ios_check "a folder without a project is an error" 2
because "no Xcode project"

# --- check-dependencies.sh ---------------------------------------------------
#
# Each case is a small Dart package resolved by a real `dart pub get --offline`,
# so the check is tested against lockfiles pub actually writes. The packages
# used (meta, collection, async) are in the pub cache after the app's pub get.

dependencies="$tool_dir/check-dependencies.sh"
read -ra dart <<<"${DART:-fvm dart}"

# pubspec <dir> <dependencies block>: a package with that block and resolve it
pubspec() {
  mkdir -p "$1"
  printf 'name: fixture\nenvironment:\n  sdk: ^3.14.0\n%s\n' "$2" >"$1/pubspec.yaml"
  (cd "$repo_dir" && "${dart[@]}" pub get --offline --directory "$1") >"$work/pub.log" 2>&1 || {
    echo "FAIL: pub get could not resolve the fixture in $1"
    sed 's/^/    /' "$work/pub.log"
    failures=$((failures + 1))
  }
}

dir="$(fresh dependencies)"
printf 'meta\n' >"$dir/direct.allowed"
printf 'async\n' >"$dir/direct-async.allowed"
: >"$dir/transitive-none.allowed"
printf 'collection\nmeta\n' >"$dir/transitive.allowed"

pubspec "$dir/allowed" $'dependencies:\n  meta: any'
expect "dependencies: an allowed direct dependency passes" 0 "$dir" \
  "$dependencies" allowed direct.allowed transitive-none.allowed
pubspec "$dir/quoted-key" $'dependencies:\n  meta: any\n  "collection": any'
expect "dependencies: a quoted key fails" 1 "$dir" "$dependencies" quoted-key direct.allowed transitive-none.allowed
because "direct dependency collection"
pubspec "$dir/flow" $'dependencies: {meta: any, collection: any}'
expect "dependencies: flow style fails" 1 "$dir" "$dependencies" flow direct.allowed transitive-none.allowed
because "direct dependency collection"
pubspec "$dir/quoted-section" $'"dependencies":\n  collection: any'
expect "dependencies: a quoted section name fails" 1 "$dir" "$dependencies" quoted-section direct.allowed transitive-none.allowed
because "direct dependency collection"
pubspec "$dir/space-colon" $'dependencies:\n  collection : any'
expect "dependencies: a space before the colon fails" 1 "$dir" "$dependencies" space-colon direct.allowed transitive-none.allowed
because "direct dependency collection"
pubspec "$dir/complex-key" $'dependencies:\n  ? collection\n  : any'
expect "dependencies: a ? complex key fails" 1 "$dir" "$dependencies" complex-key direct.allowed transitive-none.allowed
because "direct dependency collection"
pubspec "$dir/dev" $'dev_dependencies: {"collection" : any}'
expect "dependencies: a dev dependency outside the allowlist fails" 1 "$dir" "$dependencies" dev direct.allowed transitive-none.allowed
because "direct dependency collection (direct dev)"

pubspec "$dir/overrides-file" $'dependencies:\n  meta: any'
printf 'dependency_overrides:\n  meta: any\n' >"$dir/overrides-file/pubspec_overrides.yaml"
expect "dependencies: pubspec_overrides.yaml fails" 1 "$dir" "$dependencies" overrides-file direct.allowed transitive-none.allowed
because "pubspec_overrides.yaml exists"

mkdir -p "$dir/local/meta"
printf 'name: meta\nenvironment:\n  sdk: ^3.14.0\n' >"$dir/local/meta/pubspec.yaml"
pubspec "$dir/path" "dependencies:
  meta:
    path: $dir/local/meta"
expect "dependencies: a path source under an allowed name fails" 1 "$dir" "$dependencies" path direct.allowed transitive-none.allowed
because "comes from path"
pubspec "$dir/path-override" "dependencies:
  meta: any
dependency_overrides:
  meta:
    path: $dir/local/meta"
expect "dependencies: a path override under an allowed name fails" 1 "$dir" "$dependencies" path-override direct.allowed transitive-none.allowed
because "comes from path"

git init -q -b main "$dir/gitmeta"
printf 'name: meta\nenvironment:\n  sdk: ^3.14.0\n' >"$dir/gitmeta/pubspec.yaml"
git -C "$dir/gitmeta" add pubspec.yaml
git -C "$dir/gitmeta" -c user.name=fixture -c user.email=fixture@example.com commit -q -m "chore: fixture"
PUB_CACHE="$dir/git-pub-cache" pubspec "$dir/git" "dependencies:
  meta:
    git: file://$dir/gitmeta"
expect "dependencies: a git source under an allowed name fails" 1 "$dir" "$dependencies" git direct.allowed transitive-none.allowed
because "comes from git"

pubspec "$dir/transitive" $'dependencies:\n  async: any'
expect "dependencies: a transitive package that is not pinned fails" 1 "$dir" "$dependencies" transitive direct-async.allowed transitive-none.allowed
because "transitive package collection"
expect "dependencies: pinned transitive packages pass" 0 "$dir" "$dependencies" transitive direct-async.allowed transitive.allowed

mkdir -p "$dir/other-host"
sed 's#url: "https://pub.dev"#url: "https://pub.example.com"#' "$dir/allowed/pubspec.lock" >"$dir/other-host/pubspec.lock"
expect "dependencies: a package from another pub server fails" 1 "$dir" "$dependencies" other-host direct.allowed transitive-none.allowed
because "https://pub.example.com"
mkdir -p "$dir/underscore"
sed 's/^  meta:$/  _meta:/' "$dir/allowed/pubspec.lock" >"$dir/underscore/pubspec.lock"
printf '_meta\n' >"$dir/direct-underscore.allowed"
expect "dependencies: a package name with a leading underscore is read" 0 "$dir" "$dependencies" underscore direct-underscore.allowed transitive-none.allowed
mkdir -p "$dir/uppercase"
sed 's/^  meta:$/  Meta:/' "$dir/allowed/pubspec.lock" >"$dir/uppercase/pubspec.lock"
expect "dependencies: a package name that is not a lowercase identifier is an error" 2 "$dir" "$dependencies" uppercase direct.allowed transitive-none.allowed
because "invalid or repeated package name Meta"
mkdir -p "$dir/malformed"
{ cat "$dir/allowed/pubspec.lock"; printf '  extra: [meta]\n'; } >"$dir/malformed/pubspec.lock"
expect "dependencies: a lockfile in an unexpected layout is an error" 2 "$dir" "$dependencies" malformed direct.allowed transitive-none.allowed
because "unexpected line"
expect "dependencies: a missing lockfile is an error" 2 "$dir" "$dependencies" missing direct.allowed transitive-none.allowed
expect "dependencies: the app's own lockfile passes" 0 "$repo_dir" "$dependencies"

# --- check-license-pins.sh ---------------------------------------------------

pins_check="$tool_dir/check-license-pins.sh"
dir="$(fresh license-pins)"
mkdir -p "$dir/cache/hosted/pub.dev/clock-1.1.3" "$dir/cache/hosted/pub.dev/web-1.1.2"
echo "Apache License text" >"$dir/cache/hosted/pub.dev/clock-1.1.3/LICENSE"
echo "BSD license text" >"$dir/cache/hosted/pub.dev/web-1.1.2/LICENSE"
sha() { shasum -a 256 "$1" | cut -d ' ' -f 1; }
cat >"$dir/pubspec.lock" <<'LOCK'
packages:
  clock:
    dependency: transitive
    description:
      name: clock
      sha256: "0000"
      url: "https://pub.dev"
    source: hosted
    version: "1.1.3"
  web:
    dependency: transitive
    description:
      name: web
      sha256: "0000"
      url: "https://pub.dev"
    source: hosted
    version: "1.1.2"
sdks:
  dart: ">=3.14.0 <4.0.0"
LOCK
printf 'allow-dependencies-licenses: >-\n  pkg:pub/clock, pkg:pub/web\n' >"$dir/licenses.yml"
printf '# name version sha256\nclock 1.1.3 %s\nweb 1.1.2 %s\n' \
  "$(sha "$dir/cache/hosted/pub.dev/clock-1.1.3/LICENSE")" "$(sha "$dir/cache/hosted/pub.dev/web-1.1.2/LICENSE")" >"$dir/pins.lock"
pins() { PUB_CACHE="$dir/cache" "$pins_check" "$@"; }

expect "license pins: matching versions and LICENSE hashes pass" 0 "$dir" pins pubspec.lock licenses.yml pins.lock
sed 's/"1.1.2"/"1.1.3"/' "$dir/pubspec.lock" >"$dir/bumped.lock"
expect "license pins: another resolved version fails" 1 "$dir" pins bumped.lock licenses.yml pins.lock
because "web is pinned at 1.1.2 but pubspec.lock resolves 1.1.3"
sed '/^  web:/,/version:/d' "$dir/pubspec.lock" >"$dir/removed.lock"
expect "license pins: a pinned package that left the lockfile fails" 1 "$dir" pins removed.lock licenses.yml pins.lock
because "pubspec.lock resolves nothing"
cp -R "$dir/cache" "$dir/changed-cache"
echo "now a different license" >"$dir/changed-cache/hosted/pub.dev/web-1.1.2/LICENSE"
expect "license pins: a changed LICENSE fails" 1 "$dir" env PUB_CACHE="$dir/changed-cache" "$pins_check" pubspec.lock licenses.yml pins.lock
because "the LICENSE of web 1.1.2 changed"
expect "license pins: a missing LICENSE fails" 1 "$dir" env PUB_CACHE="$dir/empty-cache" "$pins_check" pubspec.lock licenses.yml pins.lock
because "not found, run pub get first"
printf 'allow-dependencies-licenses: pkg:pub/clock, pkg:pub/web, pkg:pub/http\n' >"$dir/extra.yml"
expect "license pins: an exception without a pin fails" 1 "$dir" pins pubspec.lock extra.yml pins.lock
because "http is excepted"
printf 'allow-dependencies-licenses: pkg:pub/clock\n' >"$dir/fewer.yml"
expect "license pins: a pin without an exception fails" 1 "$dir" pins pubspec.lock fewer.yml pins.lock
because "web is pinned"
printf 'clock 1.1.3\n' >"$dir/short.lock"
expect "license pins: a malformed pin line is an error" 2 "$dir" pins pubspec.lock licenses.yml short.lock
expect "license pins: the app's own pins pass" 0 "$repo_dir" "$pins_check"

# --- update-bundled-dataset.sh ----------------------------------------------

update_dataset="$tool_dir/update-bundled-dataset.sh"
# Not "dir": expect() has a local of that name, which the helpers would see.
ud="$(fresh update-dataset)"
mkdir -p "$ud/data/dataset" "$ud/app/assets/dataset"
echo '{"reviewed": true}' >"$ud/data/dataset/substances.json"
echo '{"bundled": "old"}' >"$ud/app/assets/dataset/substances.json"
git -C "$ud/data" init --quiet
git -C "$ud/data" -c user.name=t -c user.email=t@example.invalid add dataset
git -C "$ud/data" -c user.name=t -c user.email=t@example.invalid commit --quiet -m reviewed
reviewed="$(git -C "$ud/data" rev-parse HEAD)"
git -C "$ud/data" update-ref refs/remotes/origin/main "$reviewed"
echo '{"reviewed": false}' >"$ud/data/dataset/substances.json"
git -C "$ud/data" -c user.name=t -c user.email=t@example.invalid commit --quiet -am unreviewed
unreviewed="$(git -C "$ud/data" rev-parse HEAD)"
good_sha="$(git -C "$ud/data" show "$reviewed:dataset/substances.json" | shasum -a 256 | cut -d ' ' -f 1)"
old_sha="$(shasum -a 256 "$ud/app/assets/dataset/substances.json" | cut -d ' ' -f 1)"
update() { ZADRYA_DATA_DIR="$ud/data" "$update_dataset" "$@"; }
unchanged() { [[ "$(shasum -a 256 "$ud/app/assets/dataset/substances.json" | cut -d ' ' -f 1)" == "$old_sha" ]]; }

expect "update dataset: a wrong SHA-256 fails" 1 "$ud/app" update "$reviewed" "$old_sha"
because "expected $old_sha"
expect "update dataset: the bundled file is untouched after a refusal" 0 "$ud/app" unchanged
expect "update dataset: a commit not on origin/main fails" 1 "$ud/app" update "$unreviewed" "$good_sha"
because "only reviewed data is bundled"
expect "update dataset: an unknown commit fails" 1 "$ud/app" update "$(printf '%040d' 0)" "$good_sha"
because "git fetch first"
expect "update dataset: a short commit is an error" 2 "$ud/app" update "${reviewed:0:7}" "$good_sha"
expect "update dataset: an uppercase SHA-256 is an error" 2 "$ud/app" update "$reviewed" "$(tr 'a-f' 'A-F' <<<"$good_sha")"
expect "update dataset: a missing Data clone is an error" 2 "$ud/app" env ZADRYA_DATA_DIR="$ud/none" "$update_dataset" "$reviewed" "$good_sha"
only_dataset() { [[ "$(ls "$ud/app/assets/dataset")" == "substances.json" ]]; }
expect "update dataset: no temporary file is left behind" 0 "$ud/app" only_dataset
expect "update dataset: a reviewed commit with its SHA-256 is copied" 0 "$ud/app" update "$reviewed" "$good_sha"
expect "update dataset: the copy has the expected bytes" 0 "$ud/app" grep -qF '"reviewed": true' assets/dataset/substances.json

# --- check-orientation.sh ----------------------------------------------------

orientation="$tool_dir/check-orientation.sh"
dir="$(fresh orientation)"
resizable='<property android:name="android.window.PROPERTY_COMPAT_ALLOW_RESTRICTED_RESIZABILITY" android:value="true" />'
uses_sdk='<uses-sdk android:minSdkVersion="26" android:targetSdkVersion="36" />'
# launcher <file> <extra activity attributes> [<activity children>] [<application children>] [<uses-sdk>]
# The activity carries the restricted resizability opt-out and the manifest
# targets SDK 36 unless the third or fifth argument replaces them (an empty
# one leaves it out).
launcher() {
  cat >"$1" <<XML
<manifest xmlns:android="http://schemas.android.com/apk/res/android" package="io.github.zadrya.app">
  ${5-$uses_sdk}
  <application>
    ${4-}
    <activity android:name=".MainActivity" $2>
      ${3-$resizable}
      <intent-filter>
        <action android:name="android.intent.action.MAIN" />
        <category android:name="android.intent.category.LAUNCHER" />
      </intent-filter>
    </activity>
    <activity android:name="plugin.OtherActivity" />
  </application>
</manifest>
XML
}
launcher "$dir/portrait.xml" 'android:screenOrientation="portrait"'
launcher "$dir/unlocked.xml" ''
launcher "$dir/landscape.xml" 'android:screenOrientation="landscape"'
launcher "$dir/no-property.xml" 'android:screenOrientation="portrait"' ''
launcher "$dir/property-false.xml" 'android:screenOrientation="portrait"' "${resizable/true/false}"
launcher "$dir/application-property.xml" 'android:screenOrientation="portrait"' '' "$resizable"
launcher "$dir/activity-overrides.xml" 'android:screenOrientation="portrait"' "${resizable/true/false}" "$resizable"
alias_manifest() { # <file> <target activity of the alias> <attributes of the activity> <attributes of the alias>
  cat >"$1" <<XML
<manifest xmlns:android="http://schemas.android.com/apk/res/android" package="io.github.zadrya.app">
  $uses_sdk
  <application>
    <activity android:name="io.github.zadrya.app.MainActivity" $3>
      $resizable
    </activity>
    <activity-alias android:name=".IconNight" android:targetActivity="$2" $4>
      <intent-filter>
        <action android:name="android.intent.action.MAIN" />
        <category android:name="android.intent.category.LAUNCHER" />
      </intent-filter>
    </activity-alias>
  </application>
</manifest>
XML
}
alias_manifest "$dir/alias.xml" ".MainActivity" 'android:screenOrientation="portrait"' ''
alias_manifest "$dir/alias-unlocked.xml" ".MainActivity" '' 'android:screenOrientation="portrait"'
launcher "$dir/sdk-37.xml" 'android:screenOrientation="portrait"' "$resizable" '' "${uses_sdk/36/37}"
launcher "$dir/sdk-40.xml" 'android:screenOrientation="portrait"' "$resizable" '' "${uses_sdk/36/40}"
launcher "$dir/sdk-codename.xml" 'android:screenOrientation="portrait"' "$resizable" '' "${uses_sdk/36/CinnamonBun}"
launcher "$dir/no-uses-sdk.xml" 'android:screenOrientation="portrait"' "$resizable" '' ''
alias_manifest "$dir/alias-no-target.xml" ".Missing" 'android:screenOrientation="portrait"' ''
python3 -I -c 'import plistlib, sys; plistlib.dump({"UISupportedInterfaceOrientations": ["UIInterfaceOrientationPortrait"]}, open(sys.argv[1], "wb"))' "$dir/portrait.plist"
python3 -I -c 'import plistlib, sys; plistlib.dump({"UISupportedInterfaceOrientations": ["UIInterfaceOrientationPortrait", "UIInterfaceOrientationLandscapeLeft"]}, open(sys.argv[1], "wb"))' "$dir/landscape.plist"
python3 -I -c 'import plistlib, sys; plistlib.dump({"UISupportedInterfaceOrientations": ["UIInterfaceOrientationPortrait"], "UISupportedInterfaceOrientations~ipad": ["UIInterfaceOrientationPortrait"]}, open(sys.argv[1], "wb"))' "$dir/ipad.plist"

cp "$repo_dir/ios/Runner.xcodeproj/project.pbxproj" "$dir/project.pbxproj"
python3 -I -c '
import sys
text = open(sys.argv[1]).read()
open(sys.argv[2], "w").write(text.replace("TARGETED_DEVICE_FAMILY = 1;", "TARGETED_DEVICE_FAMILY = \"1,2\";", 1))
open(sys.argv[3], "w").write(text.replace("PRODUCT_BUNDLE_IDENTIFIER = io.github.zadrya.app;", "PRODUCT_BUNDLE_IDENTIFIER = io.github.zadrya.app;\n\t\t\t\tTARGETED_DEVICE_FAMILY = \"1,2\";", 1))
open(sys.argv[4], "w").write(text.replace("name = Runner;", "name = Other;"))
' "$dir/project.pbxproj" "$dir/universal.pbxproj" "$dir/override.pbxproj" "$dir/no-runner.pbxproj"
expect "orientation: portrait in the manifest and Info.plist passes" 0 "$dir" "$orientation" portrait.plist project.pbxproj portrait.xml
expect "orientation: a launcher activity without an orientation fails" 1 "$dir" "$orientation" portrait.plist project.pbxproj portrait.xml unlocked.xml
because "launcher activity .MainActivity has screenOrientation None"
expect "orientation: a landscape launcher activity fails" 1 "$dir" "$orientation" portrait.plist project.pbxproj landscape.xml
because "screenOrientation 'landscape'"
printf '<manifest xmlns:android="http://schemas.android.com/apk/res/android"><application /></manifest>\n' >"$dir/no-launcher.xml"
expect "orientation: a manifest without a launcher activity fails" 1 "$dir" "$orientation" portrait.plist project.pbxproj no-launcher.xml
because "no launcher activity found"
expect "orientation: a launcher activity without the restricted resizability property fails" 1 "$dir" "$orientation" portrait.plist project.pbxproj portrait.xml no-property.xml
because "launcher activity .MainActivity has android.window.PROPERTY_COMPAT_ALLOW_RESTRICTED_RESIZABILITY None"
expect "orientation: restricted resizability set to false fails" 1 "$dir" "$orientation" portrait.plist project.pbxproj property-false.xml
because "PROPERTY_COMPAT_ALLOW_RESTRICTED_RESIZABILITY 'false'"
expect "orientation: restricted resizability on the application passes" 0 "$dir" "$orientation" portrait.plist project.pbxproj application-property.xml
expect "orientation: false on the activity overrides true on the application" 1 "$dir" "$orientation" portrait.plist project.pbxproj activity-overrides.xml
because "PROPERTY_COMPAT_ALLOW_RESTRICTED_RESIZABILITY 'false'"
expect "orientation: a launcher alias reads the orientation and the property of its target activity" 0 "$dir" "$orientation" portrait.plist project.pbxproj alias.xml
expect "orientation: an orientation on a launcher alias, which Android ignores, does not count" 1 "$dir" "$orientation" portrait.plist project.pbxproj alias-unlocked.xml
because "launcher activity .IconNight has screenOrientation None"
expect "orientation: a launcher alias without its target activity fails" 1 "$dir" "$orientation" portrait.plist project.pbxproj alias-no-target.xml
because "launcher alias .IconNight has no target activity"
expect "orientation: targetSdk 37 fails while ADR 0006 relies on the opt-out" 1 "$dir" "$orientation" portrait.plist project.pbxproj portrait.xml sdk-37.xml
because "targetSdkVersion 37 ignores android.window.PROPERTY_COMPAT_ALLOW_RESTRICTED_RESIZABILITY"
expect "orientation: a targetSdk above 37 fails" 1 "$dir" "$orientation" portrait.plist project.pbxproj sdk-40.xml
because "targetSdkVersion 40 ignores"
expect "orientation: a targetSdk codename fails" 1 "$dir" "$orientation" portrait.plist project.pbxproj sdk-codename.xml
because "targetSdkVersion 'CinnamonBun' is not a number"
expect "orientation: a manifest without a targetSdkVersion fails" 1 "$dir" "$orientation" portrait.plist project.pbxproj no-uses-sdk.xml
because "no uses-sdk targetSdkVersion found"
expect "orientation: a landscape orientation in Info.plist fails" 1 "$dir" "$orientation" landscape.plist project.pbxproj portrait.xml
because "must be only portrait"
expect "orientation: an iPad orientation list in Info.plist fails" 1 "$dir" "$orientation" ipad.plist project.pbxproj portrait.xml
because "UISupportedInterfaceOrientations~ipad must not exist"
expect "orientation: a project-level device family of 1,2 fails" 1 "$dir" "$orientation" portrait.plist universal.pbxproj portrait.xml
because "has TARGETED_DEVICE_FAMILY '1,2', expected \"1\" (iPhone only)"
expect "orientation: a Runner configuration overriding the device family to 1,2 fails" 1 "$dir" "$orientation" portrait.plist override.pbxproj portrait.xml
because "has TARGETED_DEVICE_FAMILY '1,2'"
expect "orientation: a project without a Runner target fails" 1 "$dir" "$orientation" portrait.plist no-runner.pbxproj portrait.xml
because "expected one project and one Runner target"
expect "orientation: the app's own Info.plist passes" 0 "$dir" "$orientation" "$repo_dir/ios/Runner/Info.plist" project.pbxproj portrait.xml

# --- check-backup.sh ---------------------------------------------------------

backup="$tool_dir/check-backup.sh"
dir="$(fresh backup)"
mkdir -p "$dir/res/xml"
backup_attributes='android:allowBackup="false" android:fullBackupContent="false" android:dataExtractionRules="@xml/rules"'
# backup_manifest <file> <application attributes>
backup_manifest() {
  cat >"$1" <<XML
<manifest xmlns:android="http://schemas.android.com/apk/res/android" package="io.github.zadrya.app">
  <application android:label="Zadrya" $2>
    <activity android:name=".MainActivity" />
  </application>
</manifest>
XML
}
# backup_rules <file> <extra cloud-backup children> <extra device-transfer children> [<domains>]
# Both sections exclude every domain in <domains> (all nine by default).
backup_rules() {
  local excludes="" domain
  for domain in ${4-root file database sharedpref external device_root device_file device_database device_sharedpref}; do
    excludes+="<exclude domain=\"$domain\" path=\".\" />"
  done
  cat >"$1" <<XML
<data-extraction-rules>
  <cloud-backup>$excludes $2</cloud-backup>
  <device-transfer>$excludes $3</device-transfer>
</data-extraction-rules>
XML
}
backup_manifest "$dir/good.xml" "$backup_attributes"
backup_rules "$dir/res/xml/rules.xml" '' ''
expect "backup: Auto Backup off and every domain excluded passes" 0 "$dir" "$backup" res good.xml good.xml
because "every domain excluded"
expect "backup: the repository's source manifest and rules file pass" 0 "$dir" \
  "$backup" "$repo_dir/android/app/src/main/res" "$repo_dir/android/app/src/main/AndroidManifest.xml"

backup_manifest "$dir/allow.xml" "${backup_attributes/allowBackup=\"false\"/allowBackup=\"true\"}"
expect "backup: allowBackup true fails" 1 "$dir" "$backup" res good.xml allow.xml
because "android:allowBackup is 'true'"
backup_manifest "$dir/no-allow.xml" "${backup_attributes/android:allowBackup=\"false\"/}"
expect "backup: a missing allowBackup fails" 1 "$dir" "$backup" res no-allow.xml
because "android:allowBackup is None"
backup_manifest "$dir/full.xml" "${backup_attributes/fullBackupContent=\"false\"/fullBackupContent=\"@xml/full\"}"
expect "backup: fullBackupContent pointing to rules fails" 1 "$dir" "$backup" res full.xml
because "android:fullBackupContent is '@xml/full'"
backup_manifest "$dir/no-rules.xml" "${backup_attributes/android:dataExtractionRules=*/}"
expect "backup: a missing dataExtractionRules fails" 1 "$dir" "$backup" res no-rules.xml
because "android:dataExtractionRules is None"
backup_manifest "$dir/no-full.xml" "${backup_attributes/android:fullBackupContent=\"false\"/}"
expect "backup: a missing fullBackupContent fails" 1 "$dir" "$backup" res no-full.xml
because "android:fullBackupContent is None"
backup_manifest "$dir/agent.xml" "$backup_attributes android:backupAgent=\".Agent\""
expect "backup: a backup agent fails" 1 "$dir" "$backup" res agent.xml
because "android:backupAgent is '.Agent'"
backup_manifest "$dir/missing-file.xml" "${backup_attributes/rules\"/missing\"}"
expect "backup: dataExtractionRules pointing to no file fails" 1 "$dir" "$backup" res missing-file.xml
because "which does not exist"
backup_manifest "$dir/two-apps.xml" "$backup_attributes"
sed -i.bak 's|</manifest>|<application /></manifest>|' "$dir/two-apps.xml"
expect "backup: two application elements fail" 1 "$dir" "$backup" res two-apps.xml
because "expected one application element"
printf 'not xml\n' >"$dir/broken.xml"
expect "backup: a manifest that is not XML is an error" 1 "$dir" "$backup" res broken.xml

# rules_case <name> <description> <expected text> <backup_rules arguments...>
rules_case() {
  local name="$1" description="$2" text="$3"
  shift 3
  mkdir -p "$dir/$name/xml"
  backup_rules "$dir/$name/xml/rules.xml" "$@"
  expect "backup: $description fails" 1 "$dir" "$backup" "$name" good.xml
  because "$text"
}
rules_case include-cloud "an include in cloud-backup" "no include is allowed" '<include domain="file" path="journal" />' ''
rules_case include-transfer "an include in device-transfer" "no include is allowed" '' '<include domain="database" path="." />'
rules_case partial-path "a domain excluded only in part" "does not exclude these domains whole (path \".\"): device_sharedpref" \
  '<exclude domain="device_sharedpref" path="prefs.xml" />' '<exclude domain="device_sharedpref" path="prefs.xml" />' \
  'root file database sharedpref external device_root device_file device_database'
rules_case unknown-domain "an unknown domain" "unknown domain 'everything'" '<exclude domain="everything" path="." />' ''
rules_case other-element "an element other than exclude" "unexpected <foo> in <device-transfer>" '' '<foo />'
mkdir -p "$dir/no-transfer/xml"
printf '<data-extraction-rules><cloud-backup><exclude domain="root" path="." /></cloud-backup></data-extraction-rules>\n' \
  >"$dir/no-transfer/xml/rules.xml"
expect "backup: a rules file without device-transfer fails" 1 "$dir" "$backup" no-transfer good.xml
because "expected one <device-transfer>, found 0"
mkdir -p "$dir/two-cloud/xml"
printf '<data-extraction-rules><cloud-backup /><cloud-backup /><device-transfer /></data-extraction-rules>\n' \
  >"$dir/two-cloud/xml/rules.xml"
expect "backup: two cloud-backup sections fail" 1 "$dir" "$backup" two-cloud good.xml
because "expected one <cloud-backup>, found 2"
mkdir -p "$dir/top-level/xml"
backup_rules "$dir/top-level/xml/rules.xml" '' ''
sed -i.bak 's|</data-extraction-rules>|<extra /></data-extraction-rules>|' "$dir/top-level/xml/rules.xml"
expect "backup: an unexpected top-level child fails" 1 "$dir" "$backup" top-level good.xml
because "unexpected <extra> in <data-extraction-rules>"
rules_case no-path "an exclude without a path" "<exclude domain='file'> without a path" '<exclude domain="file" />' ''
# Copies of the rules file that could take over in some builds.
mkdir -p "$dir/app/src/main/res/xml" "$dir/app/src/main/res/xml-v31" "$dir/app/src/release/res/xml"
backup_rules "$dir/app/src/main/res/xml/rules.xml" '' ''
expect "backup: one rules file in the source sets passes" 0 "$dir" "$backup" app/src/main/res good.xml
backup_rules "$dir/app/src/main/res/xml-v31/rules.xml" '' ''
expect "backup: a qualified copy of the rules file fails" 1 "$dir" "$backup" app/src/main/res good.xml
because "xml-v31/rules.xml: another copy"
rm "$dir/app/src/main/res/xml-v31/rules.xml"
backup_rules "$dir/app/src/release/res/xml/rules.xml" '' ''
expect "backup: a copy of the rules file in another source set fails" 1 "$dir" "$backup" app/src/main/res good.xml
because "release/res/xml/rules.xml: another copy"
mkdir -p "$dir/old-format/xml"
printf '<full-backup-content><exclude domain="root" path="." /></full-backup-content>\n' >"$dir/old-format/xml/rules.xml"
expect "backup: a full-backup-content file as extraction rules fails" 1 "$dir" "$backup" old-format good.xml
because "expected <data-extraction-rules>"
mkdir -p "$dir/rules-broken/xml"
printf 'not xml\n' >"$dir/rules-broken/xml/rules.xml"
expect "backup: a rules file that is not XML fails" 1 "$dir" "$backup" rules-broken good.xml
expect "backup: no manifest is a usage error" 2 "$dir" "$backup" res

# --- ios-integration-test.sh -------------------------------------------------
#
# Stubbed xcrun and flutter. MODE picks the behaviour: pass, fail, a hang with
# no VM service in the simulator log (the app's fault, no retry), a hang where
# the simulator log has it (the tool's fault, one retry), and launches with a
# late or a missing log stream for the xcrun shim.
# Everything is private to this run, so parallel runs cannot interfere: the
# simulator id contains this shell's PID, and every long-lived stub process
# records its PID in $dir/pids, which the leftover check waits on.

ios_test="$tool_dir/ios-integration-test.sh"
dir="$(fresh ios)"
mkdir -p "$dir/bin"
stub_udid="STUB-$$-UDID"
cat >"$dir/bin/xcrun" <<'STUB'
#!/usr/bin/env bash
echo "$*" >>"$CALLS"
case "$*" in
  "simctl list devices available --json")
    echo '{"devices":{"com.apple.CoreSimulator.SimRuntime.iOS-26-5":[{"name":"iPhone 17","udid":"'"$STUB_UDID"'"}]}}' ;;
  "simctl spawn $STUB_UDID log stream"*)
    # Stays alive like a real log stream until it is killed; short sleeps,
    # so nothing outlives it by more than a moment.
    echo $$ >>"$PIDS"
    while :; do sleep 0.2; done ;;
  *"log show"*)
    [[ "$MODE" == hang-tool ]] && echo "Runner: The Dart VM service is listening on http://127.0.0.1:50123/x=/" ;;
esac
exit 0
STUB
cat >"$dir/bin/flutter" <<'STUB'
#!/usr/bin/env bash
[[ "$1" == --version ]] && { echo "Flutter stub"; exit 0; }
echo $(($(cat "$STATE" 2>/dev/null || echo 0) + 1)) >"$STATE"
echo "[   +6 ms] Waiting for VM Service port to be available..."
case "$MODE" in
  pass) echo "00:05 +1: All tests passed!" ;;
  fail) echo "00:05 +0 -1: Some tests failed."; exit 1 ;;
  hang-*)
    echo $$ >>"$PIDS"
    while :; do sleep 0.2; done ;;
  launch-late)
    # flutter's log stream starts 2 s after the launch is requested: the shim
    # must hold the launch until the stream is running.
    (sleep 2 && exec xcrun simctl spawn "$STUB_UDID" log stream --style json) &
    stream=$!
    xcrun simctl launch "$STUB_UDID" io.github.zadrya.app
    kill "$stream" 2>/dev/null
    wait "$stream" 2>/dev/null
    echo "[ +512 ms] The live display: onShow"
    echo "[   +1 ms] a line of the tool that says nothing"
    # Long enough for the lines to be shown before the run ends.
    sleep 2
    echo "00:05 +1: All tests passed!" ;;
  launch-none)
    xcrun simctl launch "$STUB_UDID" io.github.zadrya.app
    echo "00:05 +1: All tests passed!" ;;
esac
STUB
chmod +x "$dir/bin/xcrun" "$dir/bin/flutter"
: >"$dir/pids"

# ios <mode>: run the script; a case can prefix attempt, minutes (which then
# replaces attempt), launch_delay or stream_wait to change those settings
ios() {
  local seconds="${attempt:-2}"
  [[ -n "${minutes:-}" ]] && seconds=""
  rm -f "$dir/state" "$dir/calls"
  PATH="$dir/bin:$PATH" MODE="$1" STATE="$dir/state" CALLS="$dir/calls" PIDS="$dir/pids" \
    STUB_UDID="$stub_udid" FLUTTER="$dir/bin/flutter" \
    ATTEMPT_MINUTES="${minutes:-}" ATTEMPT_SECONDS="$seconds" POLL_SECONDS=1 KILL_GRACE_SECONDS=1 \
    LAUNCH_DELAY_SECONDS="${launch_delay:-1}" LOG_STREAM_WAIT_SECONDS="${stream_wait:-4}" \
    RUNNER_TEMP="$dir" "$ios_test"
}
attempts() { # <expected>
  if [[ "$(cat "$dir/state")" != "$1" ]]; then
    echo "FAIL:   ... but it ran $(cat "$dir/state") attempt(s), expected $1"
    failures=$((failures + 1))
  fi
}
# line <pattern>: the line number of the first call matching the pattern
line() { grep -n -m1 -- "$1" "$dir/calls" | cut -d: -f1 || true; }

expect "ios: a passing run passes" 0 "$dir" ios pass
attempts 1
attempt=10 expect "ios: the xcrun shim holds the launch until a late log stream starts" 0 "$dir" ios launch-late
because "xcrun shim: launching after flutter's log stream started"
if ! grep -qx "The live display: onShow" "$work/out" || grep -q "says nothing" "$work/out"; then
  echo "FAIL:   ... but the job log does not show what the system said of the live display, or shows the whole verbose log"
  failures=$((failures + 1))
fi
# The stream starts 2 s late, so a shim that really waited for it reports at
# least 1 s; a shim with only a fixed delay reports 0 and fails here.
waited_seconds="$(grep -o 'started (waited [0-9]*s)' "$work/out" | grep -o '[0-9][0-9]*' || true)"
if [[ -z "$waited_seconds" ]] || ((waited_seconds < 1)); then
  echo "FAIL:   ... but the shim reported waiting ${waited_seconds:-no} seconds, expected at least 1"
  failures=$((failures + 1))
fi
stream_line="$(line "^simctl spawn $stub_udid log stream")"
launch_line="$(line "^simctl launch $stub_udid io.github.zadrya.app\$")"
if [[ -z "$stream_line" || -z "$launch_line" ]] || ((launch_line < stream_line)); then
  echo "FAIL:   ... but the launch reached xcrun before the log stream (stream line ${stream_line:-none}, launch line ${launch_line:-none})"
  sed 's/^/    /' "$dir/calls"
  failures=$((failures + 1))
fi
attempt=10 expect "ios: the xcrun shim launches anyway after a timeout with no log stream" 0 "$dir" ios launch-none
because "xcrun shim: no log stream for $stub_udid after 4s, launching anyway"
if [[ -z "$(line "^simctl launch $stub_udid io.github.zadrya.app\$")" ]]; then
  echo "FAIL:   ... but the launch never reached the real xcrun"
  failures=$((failures + 1))
fi
launch_delay='5; touch pwned' expect "ios: a non-integer launch delay is refused" 2 "$dir" ios pass
because "launch_delay_seconds must be a non-negative integer"
stream_wait=-1 expect "ios: a non-integer log stream wait is refused" 2 "$dir" ios pass
because "log_stream_wait_seconds must be a non-negative integer"
minutes="x[\$(touch $dir/pwned)]" expect "ios: a non-integer ATTEMPT_MINUTES is refused before any arithmetic" 2 "$dir" ios pass
because "attempt_minutes must be a non-negative integer"
if [[ -e "$dir/pwned" ]]; then
  echo "FAIL:   ... but the crafted value ran a command"
  failures=$((failures + 1))
fi
expect "ios: a failing test fails without a retry" 1 "$dir" ios fail
because "no retry"
attempts 1
expect "ios: a hang with no VM service evidence fails without a retry" 125 "$dir" ios hang-app
because "nothing shows the app started"
attempts 1
expect "ios: a hang with VM service evidence retries once" 124 "$dir" ios hang-tool
because "retrying once on an erased simulator"
attempts 2

# Every stub process this run started must be gone. Killed processes can take
# a moment to be reaped, so wait for that (at most 10 s) instead of sampling.
left=""
for _ in $(seq 1 50); do
  left=""
  while read -r pid; do
    [[ -n "$pid" ]] && kill -0 "$pid" 2>/dev/null && left="$left $pid"
  done <"$dir/pids"
  [[ -z "$left" ]] && break
  sleep 0.2
done
if [[ -n "$left" ]]; then
  echo "FAIL: ios: the watchdog left processes behind:$left"
  # shellcheck disable=SC2086
  ps -o pid,ppid,pgid,command -p "$(tr ' ' ',' <<<"${left# }")" | sed 's/^/    /'
  # shellcheck disable=SC2086
  kill -KILL $left 2>/dev/null
  failures=$((failures + 1))
elif [[ ! -s "$dir/pids" ]]; then
  echo "FAIL: ios: no stub process recorded its PID, the leftover check checked nothing"
  failures=$((failures + 1))
else
  echo "ok: ios: the watchdog leaves no process behind ($(wc -l <"$dir/pids" | tr -d ' ') stub processes ended)"
fi

# --- gradle-retry.sh ---------------------------------------------------------
#
# A stub build prints, on each attempt, the next line of $PLAN: "ok" passes,
# anything else is printed as is (with \n for new lines) and fails with
# status 7. The attempts are counted in $STATE.

gradle_retry="$tool_dir/gradle-retry.sh"
dir="$(fresh gradle)"
cat >"$dir/build" <<'STUB'
#!/usr/bin/env bash
n=$(($(cat "$STATE" 2>/dev/null || echo 0) + 1))
echo "$n" >"$STATE"
line="$(sed -n "${n}p" "$PLAN")"
[[ -z "$line" ]] && line="$(tail -n 1 "$PLAN")"
[[ "$line" == ok ]] && { echo "BUILD SUCCESSFUL"; exit 0; }
printf '%b\n' "$line"
exit 7
STUB
chmod +x "$dir/build"
too_many="> Could not GET 'https://repo.maven.apache.org/maven2/com/google/crypto/tink/tink-android/1.23.0/tink-android-1.23.0.pom'.\n   > Received status code 429 from server: Too Many Requests"
unavailable="> Could not get resource 'https://dl.google.com/dl/android/maven2/x.pom'.\n   > Received status code 503 from server: Service Unavailable"
reset="> Could not resolve io.flutter:arm64_v8a_debug:1.0.0-abc.\n   > Connection reset"
missing="> Could not resolve all files for configuration ':app:debugRuntimeClasspath'.\n   > Could not find com.example:gone:1.0.\n     Searched in the following locations: https://repo.maven.apache.org/maven2/com/example/gone/1.0/gone-1.0.pom"
compile="e: file:///android/app/src/main/kotlin/MainActivity.kt:3:1 Unresolved reference 'Foo'.\n> Task :app:compileDebugKotlin FAILED"
# gradle_failure <cause>: how Gradle reports a failed build
gradle_failure() { printf '%s' "FAILURE: Build failed with an exception.\n* What went wrong:\n$1\nBUILD FAILED in 8s"; }
too_many="$(gradle_failure "$too_many")"
unavailable="$(gradle_failure "$unavailable")"
reset="$(gradle_failure "$reset")"
missing="$(gradle_failure "$missing")"
compile="$(gradle_failure "$compile")"
# What flutter prints when Gradle failed inside `flutter build` or `flutter test`
flutter_failed="> Could not GET 'https://repo.maven.apache.org/maven2/x.pom'.\n   > Received status code 429 from server: Too Many Requests\nGradle task assembleDebug failed with exit code 1"
# A download Gradle recovered from, then a build that passed and a failing
# test (the GitHub reporter and the expanded one)
recovered_then_test="> Could not GET 'https://repo.maven.apache.org/maven2/x.pom'.\n   > Received status code 429 from server: Too Many Requests\n✓ Built build/app/outputs/flutter-apk/app-debug.apk\n::group::❌ the app starts and shows the journal (failed)\n::endgroup::"
recovered_then_expanded="Could not HEAD 'https://repo.maven.apache.org/maven2/x.pom'. Received status code 503 from server\nBUILD FAILED in 1s\n00:31 +0 -1: the app starts [E]"
# gradle_retry_run <plan lines...>: run the stub through the script
gradle_retry_run() {
  printf '%s\n' "$@" >"$dir/plan"
  rm -f "$dir/state"
  PLAN="$dir/plan" STATE="$dir/state" GRADLE_RETRY_DELAYS="${delays-0 0}" RUNNER_TEMP="$dir" \
    "$gradle_retry" "$dir/build"
}
gradle_attempts() { # <expected>
  if [[ "$(cat "$dir/state")" != "$1" ]]; then
    echo "FAIL:   ... but it ran $(cat "$dir/state") attempt(s), expected $1"
    failures=$((failures + 1))
  fi
}

expect "gradle-retry: a passing build passes once" 0 "$dir" gradle_retry_run ok
gradle_attempts 1
expect "gradle-retry: a 429 from Maven Central is retried" 0 "$dir" gradle_retry_run "$too_many" ok
because "A Maven repository refused or dropped a download (attempt 1, status 7)"
gradle_attempts 2
expect "gradle-retry: a 503 and a reset connection are retried" 0 "$dir" gradle_retry_run "$unavailable" "$reset" ok
gradle_attempts 3
expect "gradle-retry: a download that keeps failing stops after the last delay with the build's status" 7 "$dir" gradle_retry_run "$too_many"
because "could not download its dependencies in 3 attempts"
gradle_attempts 3
expect "gradle-retry: a missing dependency fails at once" 7 "$dir" gradle_retry_run "$missing" ok
gradle_attempts 1
expect "gradle-retry: a compile error fails at once" 7 "$dir" gradle_retry_run "$compile" ok
because "Unresolved reference 'Foo'"
gradle_attempts 1
expect "gradle-retry: flutter's own report of a failed Gradle task is retried" 0 "$dir" gradle_retry_run "$flutter_failed" ok
gradle_attempts 2
expect "gradle-retry: a recovered 429 then a failing test is not retried" 7 "$dir" gradle_retry_run "$recovered_then_test" ok
gradle_attempts 1
expect "gradle-retry: any test runner output stops a retry" 7 "$dir" gradle_retry_run "$recovered_then_expanded" ok
gradle_attempts 1
expect "gradle-retry: a 429 without a failed build is not retried" 7 "$dir" gradle_retry_run "> Could not GET 'https://x/y.pom'.\n   > Received status code 429 from server" ok
gradle_attempts 1
# A plugin that was not found: Gradle's text is the same for a refused download
# and for a plugin that does not exist, so a stubbed curl answers for the
# repositories. $ANSWERS has one "<part of the address> <status>" per line,
# and an address without a line cannot be reached.
mkdir "$dir/bin"
cat >"$dir/bin/curl" <<'STUB'
#!/usr/bin/env bash
# An address is no pattern: a version can have brackets.
[[ " $* " == *" --globoff "* ]] || exit 3
echo "${*: -1}" >>"$ASKED"
while read -r part status; do
  [[ "${*: -1}" == *"$part"* ]] && { printf '%s' "$status"; exit 0; }
done <<<"$ANSWERS"
printf '000'
exit 6
STUB
chmod +x "$dir/bin/curl"
no_plugin="$(gradle_failure "Plugin [id: 'com.android.application', version: '9.5.3', apply false] was not found in any of the following sources:\n\n- Gradle Core Plugins (plugin is not in 'org.gradle' namespace)\n- Plugin Repositories (could not resolve plugin artifact 'com.android.application:com.android.application.gradle.plugin:9.5.3')\n  Searched in the following repositories:\n    Google\n    MavenRepo\n")"
# plugin_run <answers> <plan lines...>
plugin_run() {
  local answers="$1"
  shift
  : >"$dir/asked"
  ANSWERS="$answers" ASKED="$dir/asked" PATH="$dir/bin:$PATH" gradle_retry_run "$@"
}
expect "gradle-retry: a plugin not found that a repository has is retried" 0 "$dir" \
  plugin_run $'dl.google.com 200\nrepo.maven 404' "$no_plugin" ok
because "Google answers 200 for com.android.application"
gradle_attempts 2
expect "gradle-retry: a plugin not found while a repository answers 429 is retried" 0 "$dir" \
  plugin_run $'dl.google.com 404\nrepo.maven 429' "$no_plugin" ok
gradle_attempts 2
expect "gradle-retry: it asks for the plugin's marker file" 0 "$dir" \
  grep -qxF "https://repo.maven.apache.org/maven2/com/android/application/com.android.application.gradle.plugin/9.5.3/com.android.application.gradle.plugin-9.5.3.pom" asked
expect "gradle-retry: a plugin that does not exist fails at once" 7 "$dir" \
  plugin_run $'dl.google.com 404\nrepo.maven 404' "$no_plugin" ok
gradle_attempts 1
expect "gradle-retry: a repository Gradle did not search is not asked" 7 "$dir" \
  plugin_run $'dl.google.com 404\nrepo.maven 404\nplugins.gradle.org 200' "$no_plugin" ok
gradle_attempts 1
expect "gradle-retry: a plugin not found with no repository in reach fails at once" 7 "$dir" \
  plugin_run "" "$no_plugin" ok
gradle_attempts 1
expect "gradle-retry: a plugin found nowhere after tests ran is not retried" 7 "$dir" \
  plugin_run "dl.google.com 200" "$no_plugin\n00:31 +0 -1: the app starts [E]" ok
gradle_attempts 1
delays="" expect "gradle-retry: no delays means a single attempt" 7 "$dir" gradle_retry_run "$too_many" ok
gradle_attempts 1
delays="1 x" expect "gradle-retry: a non-integer delay is refused" 2 "$dir" gradle_retry_run ok
because "GRADLE_RETRY_DELAYS must be non-negative integers"
expect "gradle-retry: a missing command is refused" 2 "$dir" "$gradle_retry"
if compgen -G "$dir/gradle-retry.*" >/dev/null; then
  echo "FAIL: gradle-retry: the log file was left behind"
  failures=$((failures + 1))
fi

# --- lint-native.sh ----------------------------------------------------------

# A repository with a Kotlin and a Swift file, and a lock with two stub linters
# for this system, served from files: each prints its name and arguments, and
# fails when a source has the word VIOLATION. A stub java runs "-jar <file>".
# Not "dir": expect() has a local of that name, which the helpers would see.
linters="$(fresh lint-native)"
native="$linters/repo"
mkdir -p "$native/tool" "$native/android/app" "$native/ios/Runner" "$native/ios/ephemeral" "$linters/bin" "$linters/tmp"
cp "$tool_dir/lint-native.sh" "$native/tool/"
cat >"$linters/ktlint" <<'STUB'
#!/usr/bin/env bash
echo "$(basename "$0" | cut -d - -f 1) $*"
for file in "$@"; do
  case "$file" in *.kt | *.swift) if grep -q VIOLATION "$file"; then exit 2; fi ;; esac
done
STUB
cat >"$linters/bin/java" <<'STUB'
#!/usr/bin/env bash
[[ "$1" == -version ]] && exit 0
shift
exec bash "$@"
STUB
chmod +x "$linters/bin/java"
# A move into the store from another directory may not be one step.
cat >"$linters/bin/mv" <<'STUB'
#!/usr/bin/env bash
if [[ "$(dirname "$1")" != "$(dirname "$2")" ]]; then
  echo "moved from another directory: $1" >&2
  exit 9
fi
exec /bin/mv "$@"
STUB
chmod +x "$linters/bin/mv"
python3 -I -c '
import sys, zipfile
with zipfile.ZipFile(sys.argv[2], "w") as archive:
    archive.write(sys.argv[1], "swiftlint-static")
' "$linters/ktlint" "$linters/swiftlint.zip"
sha() { shasum -a 256 "$1" | cut -d ' ' -f 1; }
native_lock() { # <sha256 of ktlint>
  echo "ktlint 1 any any $1 file://$linters/ktlint"
  echo "swiftlint 1 $(uname -s) $(uname -m) $(sha "$linters/swiftlint.zip") file://$linters/swiftlint.zip"
}
native_lock "$(sha "$linters/ktlint")" >"$native/tool/native-linters.lock"
echo "class A" >"$native/android/app/A.kt"
echo "class B" >"$native/ios/Runner/B.swift"
echo "ephemeral/" >"$native/.gitignore"
echo "VIOLATION" >"$native/ios/ephemeral/Generated.swift"
echo "text" >"$native/README.md"
native_commit() {
  git -C "$native" add -A
  git -C "$native" -c user.name=t -c user.email=t@t commit -q -m "$1"
}
git -C "$native" init -q
native_commit base
lint_native() {
  env -u JAVA_HOME PATH="$linters/bin:$PATH" TMPDIR="$linters/tmp" \
    NATIVE_LINTERS_DIR="$linters/store" tool/lint-native.sh "$@"
}

expect "lint-native: runs both linters on the files git knows" 0 "$native" lint_native
because "ktlint --relative --log-level=error android/app/A.kt"
because "--config ios/.swiftlint.yml ios/Runner/B.swift"
because "ktlint found nothing in 1 Kotlin files"
because "SwiftLint found nothing in 1 Swift files"
expect "lint-native: --changed does nothing without a change" 0 "$native" lint_native --changed
because "no native code changed"
echo "more" >>"$native/README.md"
expect "lint-native: --changed does nothing for another file" 0 "$native" lint_native --changed
because "no native code changed"
echo "VIOLATION" >"$native/ios/Runner/C.swift"
expect "lint-native: --changed lints a new Swift file and fails" 1 "$native" lint_native --changed
because "ios/Runner/C.swift"
rm "$native/ios/Runner/C.swift"
echo "VIOLATION" >>"$native/android/app/A.kt"
expect "lint-native: --changed lints a changed Kotlin file and fails" 1 "$native" lint_native --changed
because "SwiftLint found nothing in 1 Swift files"
native_commit violation
expect "lint-native: a committed violation fails the full run" 1 "$native" lint_native
rm "$native/android/app/A.kt"
expect "lint-native: a deleted file is not linted" 0 "$native" lint_native
because "SwiftLint found nothing in 1 Swift files"
git -C "$native" reset -q --hard HEAD^
expect "lint-native: --fix asks both linters to correct" 0 "$native" lint_native --fix
because "ktlint --relative --log-level=error --format android/app/A.kt"
because "--config ios/.swiftlint.yml --fix ios/Runner/B.swift"
because "ktlint found nothing in 1 Kotlin files"
because "SwiftLint found nothing in 1 Swift files"
# Replaced after the download by files that find nothing in any source.
echo "VIOLATION" >>"$native/ios/Runner/B.swift"
for kept in "$linters/store"/*; do
  printf '#!/bin/sh\nexit 0\n' >"$kept"
  chmod +x "$kept"
done
expect "lint-native: a kept linter that was replaced is not run" 1 "$native" lint_native
because "the kept ktlint is not the pinned file"
because "the kept swiftlint is not the pinned file"
because "--config ios/.swiftlint.yml ios/Runner/B.swift"
because "ktlint found nothing in 1 Kotlin files"
git -C "$native" checkout -q ios
expect "lint-native: a kept linter that is the pinned file is not downloaded again" 0 "$native" \
  sh -c '! "$@" 2>&1 | grep downloading' sh env -u JAVA_HOME PATH="$linters/bin:$PATH" \
  NATIVE_LINTERS_DIR="$linters/store" tool/lint-native.sh
native_lock "$(printf '0%.0s' {1..64})" >"$native/tool/native-linters.lock"
expect "lint-native: a download with another SHA-256 is refused" 1 "$native" lint_native
because "SHA-256 mismatch"
expect "lint-native: an unknown option is refused" 2 "$native" lint_native --other
if compgen -G "$linters/tmp/*" >/dev/null || compgen -G "$linters/store/.*[!.]*" >/dev/null; then
  echo "FAIL: lint-native: a temporary file was left behind"
  failures=$((failures + 1))
fi

# --- android-integration-test.sh ---------------------------------------------
#
# A stubbed flutter builds (failing when BUILD_FAILS is set, after a 429 so
# that the Gradle retry sees a download failure) and records each build in
# $BUILDS. Each test run prints the output of the next word of $PLAN (the
# last one repeats) in the GitHub reporter's format CI gets, and fails with
# status 1 unless it passed. Test runs are counted in $STATE, and the
# arguments of the last one recorded in $ARGS. A run lasts $waits: seconds,
# or until the script has said a line that begins so, once more for each run. The
# script says that it granted only after adb did, and not once the tests ended.

android_test="$tool_dir/android-integration-test.sh"
dir="$(fresh android)"
cat >"$dir/flutter" <<'STUB'
#!/usr/bin/env bash
if [[ "$1" == build ]]; then
  echo "$*" >>"$BUILDS"
  if [[ -n "${BUILD_FAILS:-}" ]]; then
    echo "> Could not GET 'https://repo.maven.apache.org/maven2/x.pom'."
    echo "   > Received status code 429 from server: Too Many Requests"
    echo "Gradle task assembleDebug failed with exit code 1"
    exit 1
  fi
  echo "✓ Built build/app/outputs/flutter-apk/app-debug.apk"
  exit 0
fi
echo "$*" >"$ARGS"
n=$(($(cat "$STATE" 2>/dev/null || echo 0) + 1))
echo "$n" >"$STATE"
read -ra plan <"$PLAN"
outcome="${plan[n - 1]:-${plan[${#plan[@]} - 1]}}"
file=/work/integration_test/app_test.dart
echo "Installing build/app/outputs/flutter-apk/app-debug.apk...          616ms"
case "${waits:-}" in
  "") ;;
  [0-9]*) sleep "$waits" ;;
  *) # at most 20 seconds
    for ((i = 0; i < 400; i++)); do
      (($(grep -c "^$waits" "$SAID") < n)) || break
      sleep 0.05
    done ;;
esac
dds_load() {
  echo "::group::❌ loading $file (failed)"
  echo "Failed to load \"$file\": Failed to start Dart Development Service"
  echo "::endgroup::"
}
case "$outcome" in
  pass)
    echo "✅ the app starts and shows the journal"
    echo "🎉 1 test passed." ;;
  dds)
    dds_load
    echo "::error::0 tests passed, 1 failed." ;;
  recovered-test)
    # A download Gradle retried by itself, then a failing test
    echo "> Could not GET 'https://repo.maven.apache.org/maven2/x.pom'."
    echo "   > Received status code 429 from server: Too Many Requests"
    echo "::group::❌ the app starts and shows the journal (failed)"
    echo "::endgroup::"
    echo "::error::0 tests passed, 1 failed." ;;
  test)
    echo "::group::❌ the app starts and shows the journal (failed)"
    echo "Expected: exactly one matching candidate"
    echo "::endgroup::"
    echo "::error::0 tests passed, 1 failed." ;;
  dds-and-test)
    dds_load
    echo "::group::❌ another file: a test (failed)"
    echo "::endgroup::"
    echo "::error::0 tests passed, 2 failed." ;;
  compile)
    echo "::group::❌ loading $file (failed)"
    echo "Failed to load \"$file\": integration_test/app_test.dart:3:8: Error: Not found: 'x.dart'"
    echo "::endgroup::" ;;
  dds-expanded)
    echo "00:20 +0 -1: loading $file [E]"
    echo "  Failed to load \"$file\": Failed to start Dart Development Service"
    echo "00:20 +0 -1: Some tests failed." ;;
  test-expanded)
    echo "00:20 +0 -1: loading $file [E]"
    echo "  Failed to load \"$file\": Failed to start Dart Development Service"
    echo "00:31 +0 -2: the app starts [E]"
    echo "00:31 +0 -2: Some tests failed." ;;
esac
[[ "$outcome" == pass ]] || exit 1
STUB
chmod +x "$dir/flutter"
# A stubbed adb records its calls in $ADB_CALLS. It grants nothing for the first
# $ADB_REFUSALS tries, and logs one line that matters and one that does not.
cat >"$dir/adb" <<'STUB'
#!/usr/bin/env bash
echo "$*" >>"$ADB_CALLS"
if [[ "$1" == -s ]]; then
  shift 2
fi
if [[ "$1" == logcat && -n "${ADB_HANGS:-}" ]]; then
  echo "- waiting for device -" >&2
  exec sleep 30
fi
case "$*" in
  start-server) echo "* daemon not running; starting now" >&2 ;;
  get-serialno) echo "${ADB_SERIAL:-emulator-5554}" ;;
  uninstall*) exit 1 ;;
  *"pm grant"*)
    if (($(grep -c "pm grant" "$ADB_CALLS") <= ${ADB_REFUSALS:-0})); then
      echo "Unknown package"
      exit 255
    fi
    ;;
  *"-b crash"*) echo "FATAL EXCEPTION: main" ;;
  logcat*)
    echo "I/am_proc_died( 600): [0,1234,io.github.zadrya.app]"
    echo "I/Zygote  (  300): Process 1234 exited due to signal 9 (Killed)"
    echo "I/flutter ( 1234): The Dart VM service is listening on http://127.0.0.1:1/"
    echo "I/Other: nothing of ours"
    ;;
esac
STUB
chmod +x "$dir/adb"
# android_run <plan>: run the script with the stubs; a case can prefix device
# and ci
android_run() {
  echo "$1" >"$dir/plan"
  rm -f "$dir/state" "$dir/args" "$dir/builds" "$dir/adb-calls"
  CI="${ci:-}" GRANT_DELAY="${grant_delay:-0}" TMPDIR="$dir" SAID="$work/out" ADB="$dir/adb" ADB_CALLS="$dir/adb-calls" PLAN="$dir/plan" STATE="$dir/state" ARGS="$dir/args" BUILDS="$dir/builds" FLUTTER="$dir/flutter" \
    DEVICE="${device:-}" DDS_RETRY_DELAY=0 GRADLE_RETRY_DELAYS="" RUNNER_TEMP="$dir" "$android_test"
}
android_attempts() { # <expected>
  if [[ "$(cat "$dir/state")" != "$1" ]]; then
    echo "FAIL:   ... but it ran $(cat "$dir/state") attempt(s), expected $1"
    failures=$((failures + 1))
  fi
}

expect "android: a passing run passes once" 0 "$dir" android_run pass
because "integration tests passed"
android_attempts 1
if [[ "$(cat "$dir/builds")" != "build apk --debug" ]]; then
  echo "FAIL:   ... but the builds were '$(cat "$dir/builds")', expected one debug APK build"
  failures=$((failures + 1))
fi
BUILD_FAILS=1 expect "android: a failed build runs no test" 1 "$dir" android_run pass
because "the debug build failed: no test ran"
if [[ -e "$dir/state" ]]; then
  echo "FAIL:   ... but the tests ran"
  failures=$((failures + 1))
fi
expect "android: a recovered 429 then a failing test fails without a retry" 1 "$dir" android_run "recovered-test pass"
because "no retry"
android_attempts 1
if [[ "$(cat "$dir/args")" != "test integration_test" ]]; then
  echo "FAIL:   ... but flutter got '$(cat "$dir/args")'"
  failures=$((failures + 1))
fi
device=emulator-5554 expect "android: DEVICE selects the device" 0 "$dir" android_run pass
if [[ "$(cat "$dir/args")" != "test integration_test -d emulator-5554" ]]; then
  echo "FAIL:   ... but flutter got '$(cat "$dir/args")'"
  failures=$((failures + 1))
fi
expect "android: a Dart Development Service failure is retried once" 0 "$dir" android_run "dds pass"
because "retrying once"
android_attempts 2
expect "android: the same failure twice fails" 1 "$dir" android_run dds
because "could not start the Dart Development Service twice"
android_attempts 2
expect "android: the expanded reporter's form is recognised" 0 "$dir" android_run "dds-expanded pass"
android_attempts 2
expect "android: a failing test fails without a retry" 1 "$dir" android_run "test pass"
because "no retry"
android_attempts 1
expect "android: a service failure next to a failing test fails without a retry" 1 "$dir" android_run "dds-and-test pass"
because "no retry"
android_attempts 1
expect "android: the same with the expanded reporter" 1 "$dir" android_run "test-expanded pass"
android_attempts 1
expect "android: a file that does not compile fails without a retry" 1 "$dir" android_run "compile pass"
because "no retry"
android_attempts 1
expect "android: a retry that fails a test fails" 1 "$dir" android_run "dds test"
because "no retry"
android_attempts 2
# android_adb <expected>: the calls of adb, one a line, repeated ones once
android_adb() {
  local calls
  calls="$(uniq "$dir/adb-calls" 2>/dev/null)"
  if [[ "$calls" != "$1" ]]; then
    echo "FAIL:   ... but adb got '$calls'"
    failures=$((failures + 1))
  fi
}
android_grant="-s emulator-5554 uninstall io.github.zadrya.app
-s emulator-5554 shell pm grant io.github.zadrya.app android.permission.POST_NOTIFICATIONS"
android_start="start-server
get-serialno"
android_log="-s emulator-5554 get-state
-s emulator-5554 logcat -d -b crash -v time -v UTC -t 100
-s emulator-5554 logcat -d -b main,system,events -v time -v UTC
-s emulator-5554 logcat -d -b main -v time -v UTC"
expect "android: outside CI the permissions are left alone" 0 "$dir" android_run pass
android_adb ""
expect "android: nor is the log of a phone read when a test fails" 1 "$dir" android_run test
android_adb ""
ci=true device=emulator-5554 expect "android: with DEVICE they are left alone in CI too" 0 "$dir" android_run pass
android_adb ""
# The stubbed tests end only when the permission is there.
ci=true waits=granted ADB_REFUSALS=3 expect "android: in CI it is granted beside the tests, once the app is there" 0 "$dir" android_run pass
because "granted POST_NOTIFICATIONS to io.github.zadrya.app"
android_adb "$android_start
$android_grant"
if [[ "$(cat "$dir/args")" != "test integration_test -d emulator-5554 --dart-define=ZADRYA_NOTIFICATIONS_GRANTED=true" ]]; then
  echo "FAIL:   ... but flutter got '$(cat "$dir/args")'"
  failures=$((failures + 1))
fi
echo "the transport of the emulator is gone" >"$dir/adb.$(id -u).log"
ci=true waits=granted expect "android: a retry grants it again, and each failed run prints the log" 1 "$dir" android_run "dds test"
because "am_proc_died( 600): [0,1234,io.github.zadrya.app]"
because "Process 1234 exited due to signal 9"
because "The Dart VM service is listening"
because "transport of the emulator is gone"
because "FATAL EXCEPTION: main"
android_adb "$android_start
$android_grant
$android_log
$android_grant
$android_log"
# "adb logcat" waits for a device that is gone.
android_since=$SECONDS
ci=true ADB_HANGS=1 EVIDENCE_LIMIT=1 waits=granted expect "android: a log that never ends keeps neither the retry" 0 "$dir" android_run "dds pass"
because "stopped: adb did not end in 1 seconds"
because "waiting for device"
because "retrying once"
android_attempts 2
ci=true ADB_HANGS=1 EVIDENCE_LIMIT=1 waits=granted expect "android: nor the status of flutter" 1 "$dir" android_run test
because "no retry"
android_attempts 1
if ((SECONDS - android_since >= 25)); then
  echo "FAIL:   ... but it waited for adb"
  failures=$((failures + 1))
fi
ci=true GRANT_LIMIT=08 waits=granted expect "android: a limit with a leading zero is a decimal number" 0 "$dir" android_run pass
because "granted POST_NOTIFICATIONS to io.github.zadrya.app"
ci=true GRANT_LIMIT=0 ADB_REFUSALS=99 waits="error: could not grant" expect "android: a permission that cannot be granted is told, and the tests decide" 0 "$dir" android_run pass
because "could not grant POST_NOTIFICATIONS to io.github.zadrya.app in 0 seconds: Unknown package"
ci=true GRANT_LIMIT=60 ADB_REFUSALS=99999 waits=0.5 expect "android: the tries end with the tests" 0 "$dir" android_run pass
sleep 0.3
android_tries="$(wc -l <"$dir/adb-calls")"
sleep 0.5
if [[ "$(wc -l <"$dir/adb-calls")" != "$android_tries" ]]; then
  echo "FAIL:   ... but adb is still called"
  failures=$((failures + 1))
fi
for android_serial in R5CT1234567 unknown "error: more than one device/emulator"; do
  ci=true ADB_SERIAL="$android_serial" expect "android: in CI nothing is removed from '$android_serial'" 2 "$dir" android_run pass
  because "got '$android_serial'"
  android_adb "$android_start"
  if [[ -e "$dir/state" || -e "$dir/builds" ]]; then
    echo "FAIL:   ... but flutter ran"
    failures=$((failures + 1))
  fi
done
grant_delay=x expect "android: a non-integer delay between two grants is refused" 2 "$dir" android_run pass
because "GRANT_DELAY must be a non-negative integer"
GRANT_LIMIT=-1 expect "android: a negative limit for the grant is refused" 2 "$dir" android_run pass
because "GRANT_LIMIT must be a non-negative integer"
EVIDENCE_LIMIT=1s expect "android: a limit for the log with a unit is refused" 2 "$dir" android_run pass
because "EVIDENCE_LIMIT must be a non-negative integer"
for limit in 0 00; do
  EVIDENCE_LIMIT="$limit" expect "android: a limit of $limit for the log, which is none, is refused" 2 "$dir" android_run pass
  because "EVIDENCE_LIMIT must be at least 1"
done
DDS_RETRY_DELAY=x expect "android: a non-integer retry delay is refused" 2 "$dir" "$android_test"
because "DDS_RETRY_DELAY must be a non-negative integer"
if compgen -G "$dir/android-integration.*" >/dev/null; then
  echo "FAIL: android: the log file was left behind"
  failures=$((failures + 1))
fi

# --- check-frozen-schemas.sh --------------------------------------------------

frozen="$tool_dir/check-frozen-schemas.sh"
# commit_all <directory> <message>: a commit of everything in a fixture
commit_all() {
  git -C "$1" add -A
  git -C "$1" -c user.name=t -c user.email=t@t commit -q -m "$2"
}
dir="$(fresh frozen)"
git -C "$dir" init -q -b main
mkdir -p "$dir/drift_schemas/app_database" "$dir/docs/export" "$dir/lib"
echo '{"v": 1}' >"$dir/drift_schemas/app_database/drift_schema_v1.json"
echo '{"v": 1}' >"$dir/docs/export/zadrya-export-v1.schema.json"
commit_all "$dir" one
echo '{"v": 1, "x": 1}' >"$dir/docs/export/zadrya-export-v1.schema.json"
expect "frozen schemas: before the first shared version they may change" 0 "$dir" "$frozen"
because "unchanged since 0 shared version(s)"
git -C "$dir" checkout -q .
git -C "$dir" tag v0.1.0
git -C "$dir" tag vendored
echo x >"$dir/lib/a.dart"
echo '{"v": 2}' >"$dir/drift_schemas/app_database/drift_schema_v2.json"
echo '{"v": 2}' >"$dir/docs/export/zadrya-export-v2.schema.json"
commit_all "$dir" two
expect "frozen schemas: new versions next to them pass" 0 "$dir/lib" "$frozen"
because "unchanged since 1 shared version(s)"
git -C "$dir" tag v0.2.0
for frozen_file in drift_schemas/app_database/drift_schema_v1.json docs/export/zadrya-export-v1.schema.json; do
  echo '{"v": 1, "x": 1}' >"$dir/$frozen_file"
  expect "frozen schemas: a change of $frozen_file fails" 1 "$dir" "$frozen"
  because "$frozen_file is frozen since v0.1.0"
  rm "${dir:?}/${frozen_file:?}"
  expect "frozen schemas: so does its removal" 1 "$dir" "$frozen"
  because "$frozen_file is frozen since v0.1.0"
  git -C "$dir" checkout -q .
done
echo '{"v": 3}' >"$dir/drift_schemas/app_database/drift_schema_v2.json"
commit_all "$dir" three
expect "frozen schemas: a later version freezes its own, also once it is committed" 1 "$dir" "$frozen"
because "drift_schema_v2.json is frozen since v0.2.0"
shallow="$(fresh frozen-shallow)"
git clone -q --depth 1 "file://$dir" "$shallow" 2>/dev/null
CI=true expect "frozen schemas: a clone without the tags is no pass in CI" 1 "$shallow" "$frozen"
because "this clone is shallow"

# --- release-apk.sh -----------------------------------------------------------
#
# A keystore here is a text file: its password, the name of its key and the owner
# of the certificate, which is all of the certificate. The stubbed apksigner adds
# its digest and the owner to the end of the file it signs. Each stub fails when an argument holds the
# password, and flutter when its environment does.

release_apk="$tool_dir/release-apk.sh"
stubs="$(fresh release-stubs)"
mkdir -p "$stubs/java/bin" "$stubs/sdk/build-tools/9.0.0" "$stubs/sdk/build-tools/36.0.0"
debug_digest="$(printf 'd%.0s' {1..64})"
owner_digest="$(echo "CN=Zadrya" | shasum -a 256 | cut -d ' ' -f 1)"
cat >"$stubs/no-password" <<'STUB'
if [[ "$*" == *correct-horse* ]]; then
  echo "the password is in the arguments" >&2
  exit 99
fi
STUB
cat >"$stubs/java/bin/java" <<'STUB'
#!/usr/bin/env bash
STUB
cat >"$stubs/java/bin/keytool" <<'STUB'
#!/usr/bin/env bash
source "$STUBS/no-password"
if [[ "$1 $2" == "-printcert -file" ]]; then
  echo "Owner: $(cat "$3")"
  exit 0
fi
[[ "$1 $2 $4 $6 $7 $8" == "-exportcert -keystore -alias -storepass:env KEYSTORE_PASSWORD -file" ]] || exit 98
read -r password name owner <"$3"
[[ "$KEYSTORE_PASSWORD" == "$password" && "$5" == "$name" ]] || exit 1
echo "$owner" >"$9"
STUB
cat >"$stubs/sdk/build-tools/36.0.0/apksigner" <<'STUB'
#!/usr/bin/env bash
source "$STUBS/no-password"
if [[ "$1" == verify ]]; then
  [[ -z "${UNSIGNED:-}" ]] || exit 1
  read -r digest owner < <(tail -n 1 "${@: -1}")
  echo "Signer #1 certificate DN: $owner"
  echo "Signer #1 certificate SHA-256 digest: $digest"
  exit 0
fi
[[ "$*" == *"--ks-pass env:KEYSTORE_PASSWORD"* && -n "$KEYSTORE_PASSWORD" ]] || exit 98
while (($# > 1)); do
  case "$1" in
    --ks) read -r _ _ owner <"${SIGNS_WITH:-$2}" ;;
    --out) out="$2" ;;
  esac
  shift
done
sed '$d' "$1" >"$out"
echo "$(echo "$owner" | shasum -a 256 | cut -d ' ' -f 1) $owner" >>"$out"
STUB
cat >"$stubs/sdk/build-tools/36.0.0/zipalign" <<'STUB'
#!/usr/bin/env bash
STUB
cat >"$stubs/sdk/build-tools/36.0.0/aapt2" <<'STUB'
#!/usr/bin/env bash
echo "package: name='io.github.zadrya.app' versionCode='${BUILT_CODE:-7}' versionName='${BUILT_NAME:-0.3.0}' platformBuildVersionCode='37'"
[[ -z "${DEBUGGABLE:-}" ]] || echo application-debuggable
STUB
cat >"$stubs/flutter" <<'STUB'
#!/usr/bin/env bash
source "$STUBS/no-password"
if env | grep -q correct-horse; then
  echo "the password is in the environment of the build" >&2
  exit 99
fi
echo "$*" >"$STUBS/args"
[[ -z "${CHANGES:-}" ]] || touch new
mkdir -p build/app/outputs/flutter-apk
python3 -I - "${MISSING:-}" "$DEBUG_DIGEST" "${ALSO:-}" <<'PYTHON'
import sys, zipfile
path = "build/app/outputs/flutter-apk/app-release.apk"
with zipfile.ZipFile(path, "w") as apk:
    for abi in ("armeabi-v7a", "arm64-v8a"):
        for name in ("libapp.so", "libflutter.so", "libsqlite3mc.so", "libother.so"):
            if f"{abi}/{name}" != sys.argv[1]:
                apk.writestr(f"lib/{abi}/{name}", "x")
    if sys.argv[3]:
        apk.writestr(f"lib/{sys.argv[3]}/libother.so", "x")
with open(path, "a") as apk:
    apk.write(f"\n{sys.argv[2]} C=US, O=Android, CN=Android Debug\n")
PYTHON
STUB
chmod +x "$stubs/flutter" "$stubs/java/bin/"* "$stubs/sdk/build-tools/36.0.0/"*
keys="$(fresh release-keys)"
echo "correct-horse zadrya CN=Zadrya" >"$keys/owner.p12"
echo "correct-horse zadrya CN=Zadrya, O=second" >"$keys/second.p12"
echo "correct-horse zadrya C=US, O=Android, CN=Android Debug" >"$keys/debug.p12"

origin="$(fresh release-origin)"
git -C "$origin" init -q --bare -b main
dir="$(fresh release)"
git -C "$dir" init -q -b main
git -C "$dir" remote add origin "$origin"
echo "build/" >"$dir/.gitignore"
printf 'name: zadrya\nversion: 0.1.0+5\n' >"$dir/pubspec.yaml"
mkdir -p "$dir/docs/export" "$dir/tool"
echo '{"v": 1}' >"$dir/docs/export/zadrya-export-v1.schema.json"
# release_commit <message>: a commit that is merged
release_commit() {
  commit_all "$dir" "$1"
  git -C "$dir" -c push.negotiate=false push -qf origin HEAD:refs/heads/main
}
# release_version <version>: such a commit with this version in pubspec.yaml
release_version() {
  printf 'name: zadrya\nversion: %s\n' "$1" >"$dir/pubspec.yaml"
  release_commit "$1"
}
# release_run: with the stubs; a case can prefix key, password and alias
release_run() {
  STUBS="$stubs" DEBUG_DIGEST="${gradle_digest:-$debug_digest}" FLUTTER="$stubs/flutter" JAVA_HOME="$stubs/java" \
    ANDROID_HOME="${sdk-$stubs/sdk}" GRADLE_RETRY_DELAYS="" ZADRYA_KEYSTORE="${key-$keys/owner.p12}" \
    ZADRYA_KEYSTORE_PASSWORD="${password-correct-horse}" ZADRYA_KEY_ALIAS="${alias:-}" \
    "$release_apk" "$@" </dev/null
}
release_part() { release_run "$@"; }
# release_refused <text>: the case failed for this reason and left no file
release_refused() {
  because "$1"
  if compgen -G "$dir/build/release/*" >/dev/null; then
    echo "FAIL:   ... but it wrote a file"
    failures=$((failures + 1))
  fi
}
# The first version: the certificate comes before the file.
release_commit one
expect "release: before the first file, the certificate has to be committed" 1 "$dir" release_run
release_refused "echo $owner_digest >tool/release-certificate.sha256"
echo "$owner_digest" >"$dir/tool/release-certificate.sha256"
release_commit certificate
BUILT_CODE=5 BUILT_NAME=0.1.0 expect "release: then the first file is made" 0 "$dir" release_run
because "git tag -a v0.1.0 $(git -C "$dir" rev-parse HEAD) -m \"Zadrya 0.1.0\" && git push origin v0.1.0"
because "NOT READY TO SHARE"
because "gh release create v0.1.0 build/release/0.1.0-5/zadrya.apk build/release/0.1.0-5/zadrya.apk.sha256 --repo Zadrya/Application --verify-tag --latest --title \"Zadrya 0.1.0\" --notes "
rm -r "${dir:?}/build/release"
git -C "$dir" tag v0.1.0
release_version 0.3.0+7
BUILT_CODE=6 expect "release: a build of another version is refused" 1 "$dir" release_run
release_refused "the build is not version 0.3.0+7"
DEBUGGABLE=1 expect "release: a debuggable build is refused" 1 "$dir" release_run
release_refused "the build is debuggable"
MISSING=armeabi-v7a/libsqlite3mc.so expect "release: a build without a library for an ABI is refused" 1 "$dir" release_run
release_refused "the build has no libsqlite3mc.so for armeabi-v7a"
MISSING=arm64-v8a/libother.so expect "release: nor may one of a package be missing" 1 "$dir" release_run
release_refused "the native libraries for arm64-v8a are not those for armeabi-v7a"
ALSO=x86_64 expect "release: a library alone for another ABI is refused" 1 "$dir" release_run
release_refused "native libraries for other architectures"
UNSIGNED=1 expect "release: a signature that is not valid is refused" 1 "$dir" release_run
release_refused "could not read the signature"
gradle_digest="$owner_digest" expect "release: so is the certificate that Gradle signed with" 1 "$dir" release_run
release_refused "still signed with the debug key"
SIGNS_WITH="$keys/second.p12" expect "release: so is a file that got another certificate" 1 "$dir" release_run
release_refused "the file is not signed with the certificate in"
CHANGES=1 expect "release: so is a build during which the repository changed" 1 "$dir" release_run
release_refused "the repository changed during the build"
rm "${dir:?}/new"
rm -f "${stubs:?}/args"
key="$keys/debug.p12" expect "release: a debug key in the keystore is refused" 1 "$dir" release_run
release_refused "this keystore holds a debug key"
key="$keys/second.p12" expect "release: another key could not update the app, and is refused" 1 "$dir" release_run
release_refused "this is not the key of the versions that were shared"
sdk="$stubs/none" expect "release: a missing SDK is told" 1 "$dir" release_run
release_refused "no apksigner in $stubs/none/build-tools"
sdk='' HOME="$stubs/none" expect "release: also where Android Studio puts it" 1 "$dir" release_run
release_refused "no apksigner in $stubs/none/Library/Android/sdk/build-tools"
key='' expect "release: without a key there is no file" 1 "$dir" release_run
release_refused "ZADRYA_KEYSTORE is not set"
key="$keys/none.p12" expect "release: nor with one that is not there" 1 "$dir" release_run
release_refused "there is no keystore at"
password='' expect "release: nor without a password and a terminal" 1 "$dir" release_run
release_refused "ZADRYA_KEYSTORE_PASSWORD is not set"
password=wrong expect "release: a wrong password is told before the build" 1 "$dir" release_run
release_refused "does not open with this password"
alias=other expect "release: so is another key name" 1 "$dir" release_run
release_refused "has no key named other"
cp "$keys/owner.p12" "$dir/build/owner.p12"
key="$dir/build/owner.p12" expect "release: a key in the repository is refused" 1 "$dir" release_run
release_refused "the keystore is in the repository"
touch "$dir/new"
expect "release: a file that is not committed is refused" 1 "$dir" release_run
release_refused "there are uncommitted changes"
because "?? new"
rm "${dir:?}/new"
git -C "$dir" -c user.name=t -c user.email=t@t commit -q --allow-empty -m "not merged"
expect "release: a commit that is not merged is refused" 1 "$dir" release_run
release_refused "is not in origin/main"
git -C "$dir" reset -q --hard HEAD~1
git -C "$dir" rm -q tool/release-certificate.sha256
release_commit "no certificate"
key="$keys/second.p12" expect "release: after the first version, a missing certificate is refused" 1 "$dir" release_run
release_refused "is missing, and v0.1.0 was shared"
if grep -qF "$(echo "CN=Zadrya, O=second" | shasum -a 256 | cut -d ' ' -f 1)" "$work/out"; then
  echo "FAIL:   ... but it offers the certificate of the other key"
  failures=$((failures + 1))
fi
mkdir -p "$dir/tool"
echo "not a hash" >"$dir/tool/release-certificate.sha256"
release_commit "wrong certificate"
expect "release: so is a file that holds no certificate" 1 "$dir" release_run
release_refused "is not the SHA-256 of a certificate"
git -C "$dir" reset -q --hard HEAD~2
echo '{"v": 1, "x": 1}' >"$dir/docs/export/zadrya-export-v1.schema.json"
release_commit schema
expect "release: a changed schema of a shared version is refused" 1 "$dir" release_run
release_refused "is frozen since v0.1.0"
git -C "$dir" reset -q --hard HEAD~1
for release_case in "0.3.0+5|the version code 5 (after the + in pubspec.yaml) is not above 5, that of v0.1.0" \
  "0.1.0+7|version 0.1.0 was shared already" "0.3.0|has no version of the form"; do
  release_version "${release_case%%|*}"
  expect "release: the version ${release_case%%|*} is refused" 1 "$dir" release_run
  release_refused "${release_case#*|}"
  git -C "$dir" reset -q --hard HEAD~1
done
if [[ -e "$stubs/args" ]]; then
  echo "FAIL:   ... but one of these cases built first"
  failures=$((failures + 1))
fi
expect "release: the file is signed with the key of the owner" 0 "$dir" release_run
because "certificate SHA-256: $owner_digest"
because "the same as in tool/release-certificate.sha256"
because "git tag -a v0.3.0 $(git -C "$dir" rev-parse HEAD) -m"
if [[ "$(cat "$stubs/args")" != "build apk --release --target-platform android-arm,android-arm64" ]]; then
  echo "FAIL:   ... but flutter got '$(cat "$stubs/args")'"
  failures=$((failures + 1))
fi
# The website links to these names.
if [[ "$(ls "$dir/build/release/0.3.0-7")" != $'zadrya.apk\nzadrya.apk.sha256' ]]; then
  echo "FAIL:   ... but the files have other names"
  failures=$((failures + 1))
fi
if [[ "$(cat "$dir/build/release/0.3.0-7/zadrya.apk.sha256")" != "$(cd "$dir/build/release/0.3.0-7" && shasum -a 256 zadrya.apk)" ]] ||
  [[ "$(tail -n 1 "$dir/build/release/0.3.0-7/zadrya.apk")" != "$owner_digest CN=Zadrya" ]]; then
  echo "FAIL:   ... but the file or its SHA-256 is not right"
  failures=$((failures + 1))
fi
echo "$owner_digest" | tr '[:lower:]' '[:upper:]' | sed 's/../&:/g; s/:$//' >"$dir/tool/release-certificate.sha256"
release_commit "certificate as keytool writes it"
password=correct-horse expect "release: a variable named password does not reach the build" 0 "$dir" release_run
DEBUGGABLE=1 expect "release: a second run that fails" 1 "$dir" release_run
if compgen -G "$dir/build/release/0.3.0-7/*" >/dev/null; then
  echo "FAIL:   ... but the files of the first run are still there"
  failures=$((failures + 1))
fi
rm -r "${dir:?}/build/release"
# The two parts of the release workflow: the first without the key, the second
# without Gradle and Flutter.
rm -f "$stubs/args"
key="" password="" expect "release: the build part needs no key" 0 "$dir" release_part build
because "not signed yet"
if [[ ! -e "$stubs/args" ]] || compgen -G "$dir/build/release/*" >/dev/null; then
  echo "FAIL:   ... but it did not build, or it wrote a file"
  failures=$((failures + 1))
fi
rm -f "$stubs/args"
expect "release: the sign part signs that build" 0 "$dir" release_part sign
because "certificate SHA-256: $owner_digest"
if [[ -e "$stubs/args" ]] || grep -q "Still to do" "$work/out" ||
  [[ "$(tail -n 1 "$dir/build/release/0.3.0-7/zadrya.apk")" != "$owner_digest CN=Zadrya" ]]; then
  echo "FAIL:   ... but it built again, printed the steps of the owner or did not sign"
  failures=$((failures + 1))
fi
rm -r "${dir:?}/build/release"
key="$keys/second.p12" expect "release: the sign part refuses another key" 1 "$dir" release_part sign
release_refused "this is not the key of the versions that were shared"
BUILT_CODE=6 expect "release: the sign part checks the build again" 1 "$dir" release_part sign
release_refused "the build is not version 0.3.0+7"
rm "$dir/build/app/outputs/flutter-apk/app-release.apk"
expect "release: the sign part needs a build" 1 "$dir" release_part sign
release_refused "the build left no"
expect "release: another part is a usage error" 2 "$dir" release_part publish
# Shared from another clone.
git -C "$dir" -c push.negotiate=false push -q origin HEAD:refs/tags/v0.3.0
expect "release: a tag that only the server has counts" 1 "$dir" release_run
release_refused "version 0.3.0 was shared already"
git -C "$dir" remote set-url origin "$origin-gone"
expect "release: without the tags of the server there is no file" 1 "$dir" release_run
release_refused "could not fetch the tags"

# --- wait-for-ci.sh -----------------------------------------------------------
#
# The stubbed gh prints the file look-<n> at the n-th look, and fails without it.

dir="$(fresh wait)"
cat >"$dir/gh" <<'STUB'
#!/usr/bin/env bash
[[ "$2" == "repos/o/r/commits/c0ffee/check-runs?filter=latest&per_page=100" ]] || exit 98
look=$(($(cat looks 2>/dev/null || echo 0) + 1))
echo "$look" >looks
cat "look-$look"
STUB
chmod +x "$dir/gh"
# wait_run <look>...: each argument is what gh prints at one look
wait_run() {
  local number=0 look
  rm -f looks look-*
  for look in "$@"; do
    number=$((number + 1))
    [[ "$look" == broken ]] || printf '%b' "$look" >"look-$number"
  done
  PATH="$dir:$PATH" GITHUB_REPOSITORY=o/r WAIT_SECONDS=0 WAIT_LOOKS=3 "$tool_dir/wait-for-ci.sh" c0ffee lint test
}
good='lint=completed/success\ntest=completed/success\n'
expect "wait: every job passed" 0 "$dir" wait_run "$good"
expect "wait: a job that runs is waited for" 0 "$dir" wait_run 'lint=completed/success\ntest=in_progress/null\n' "$good"
expect "wait: so is one that is not there yet, and a look that fails" 0 "$dir" wait_run 'lint=completed/success\n' broken "$good"
for ended in failure cancelled skipped; do
  expect "wait: a job that ended as $ended fails" 1 "$dir" wait_run "lint=completed/success\ntest=completed/$ended\n" "$good"
  because "test did not pass on c0ffee"
done
other='lint=completed/success\ntest-x=completed/success\n'
expect "wait: a longer name is another job" 1 "$dir" wait_run "$other" "$other" "$other"
because "no result for test on c0ffee"
expect "wait: it does not wait for ever" 1 "$dir" wait_run 'lint=queued/null\n' 'lint=queued/null\n' 'lint=queued/null\n' "$good"
because "no result for lint test on c0ffee"

# --- android_smoke_test.py ----------------------------------------------------
#
# The stubbed adb is an app with three screens, the one it shows in $dir/screen.
# "Continue" is only seen after a swipe and works once the age is confirmed.

smoke_test="$tool_dir/android_smoke_test.py"
dir="$(fresh smoke)"
echo x >"$dir/app.apk"
cat >"$dir/adb" <<'STUB'
#!/usr/bin/env bash
cd "$(dirname "$0")" || exit 1
echo "$*" >>calls
[[ "$1" != -s ]] || shift 2
part() { # <text> <top> <bottom> [<checked>]
  echo "<node package=\"io.github.zadrya.app\" text=\"\" content-desc=\"$1\" checked=\"${4:-false}\" bounds=\"[0,$2][100,$3]\"/>"
}
screen="$(cat screen 2>/dev/null)"
case "$*" in
  get-serialno) echo "${ADB_SERIAL:-emulator-5554}" ;;
  install*) [[ -z "${NO_INSTALL:-}" ]] || { echo "INSTALL_FAILED_NO_MATCHING_ABIS"; exit 1; } ;;
  *resolve-activity*) printf 'priority=0\nio.github.zadrya.app/.MainActivityBlue\n' ;;
  *"am start"*)
    echo "${screen:-welcome}" >screen
    [[ "$screen" != stopped ]] || echo "${AFTER:-journal}" >screen ;;
  *"am force-stop"*) echo stopped >screen ;;
  *pidof*) [[ -n "${DIES:-}" && "$screen" == choice ]] || echo 1234 ;;
  *"logcat -d -b crash"*) [[ -z "${CRASHES:-}" ]] || echo "Process: io.github.zadrya.app, PID: 1234" ;;
  *"flutter:E"*) [[ -z "${THROWS:-}" ]] || echo "E/flutter: Unhandled Exception: x" ;;
  *"input swipe"*) touch swiped ;;
  *"input tap 50 150")
    # The first tap is lost, and one too many would take the check away.
    if [[ ! -e tapped ]]; then touch tapped; elif [[ -e adult ]]; then rm adult; else touch adult; fi ;;
  *"input tap 50 350") [[ ! -e adult ]] || echo choice >screen ;;
  *"input tap 50 550") [[ -n "${STUCK:-}" ]] || echo "${END:-journal}" >screen ;;
  *"uiautomator dump"*)
    # Not idle at the first try, as with an animation.
    [[ -e tried ]] || { touch tried; echo "ERROR: could not get idle state."; exit 0; }
    {
      echo "<?xml version='1.0' encoding='UTF-8' standalone='yes' ?><hierarchy rotation=\"0\">"
      part "" 0 1000
      echo '<node package="com.android.systemui" text="Start fresh" content-desc="" bounds="[0,0][9,9]"/>'
      case "$screen" in
        welcome)
          part "Welcome to Zadrya" 0 50
          part "I am 18 or older&#10;Zadrya is only for adults." 100 200 "$([[ ! -e adult ]] || echo true)"
          [[ ! -e swiped ]] || part Continue 300 400 ;;
        choice) part "Start fresh&#10;Begin with an empty journal." 500 600 ;;
        journal) part "Nothing logged yet. Tap + to log an ingestion." 500 600 ;;
        failed) part "Zadrya could not start" 500 600 ;;
      esac
      echo "</hierarchy>"
    } >dump ;;
  *"rm -f"*) rm -f dump ;;
  *"exec-out cat"*) cat dump 2>/dev/null || exit 1 ;;
esac
STUB
chmod +x "$dir/adb"
smoke_run() {
  rm -f "${dir:?}/screen" "${dir:?}/calls" "${dir:?}/adult" "${dir:?}/swiped" "${dir:?}/tapped" "${dir:?}/tried"
  ADB="$dir/adb" SMOKE_LIMIT="${smoke_limit:-20}" DEVICE="${device:-}" python3 -I "$smoke_test" "${apk:-app.apk}"
}
# smoke_removed: the app is not left on the emulator
smoke_removed() {
  if [[ "$(tail -n 1 "$dir/calls")" != "-s emulator-5554 uninstall io.github.zadrya.app" ]]; then
    echo "FAIL:   ... but the app is still installed"
    failures=$((failures + 1))
  fi
}
expect "smoke test: from the first launch into the journal, twice" 0 "$dir" smoke_run
because "the app starts, makes its journal and opens it again"
smoke_removed
CRASHES=1 expect "smoke test: a crash fails" 1 "$dir" smoke_run
because "error: the app crashed"
smoke_removed
THROWS=1 expect "smoke test: so does an error of Dart" 1 "$dir" smoke_run
because "the app has an unhandled exception"
DIES=1 expect "smoke test: so does a process that is gone" 1 "$dir" smoke_run
because "the process 1234 of the app is gone"
END=failed expect "smoke test: so does an app that says it could not start" 1 "$dir" smoke_run
because 'the app says "Zadrya could not start"'
AFTER=welcome expect "smoke test: so does a journal that is gone after a restart" 1 "$dir" smoke_run
because 'the app says "Welcome to Zadrya"'
smoke_limit=1 END=blank expect "smoke test: so does a screen that never comes, and says what is there" 1 "$dir" smoke_run
because "the app never showed"
because "--- what the app shows"
smoke_limit=1 STUCK=1 expect "smoke test: so does a button that does nothing" 1 "$dir" smoke_run
because '"Start fresh" does nothing'
NO_INSTALL=1 expect "smoke test: so does a file that cannot be installed" 1 "$dir" smoke_run
because "INSTALL_FAILED_NO_MATCHING_ABIS"
apk=none.apk expect "smoke test: a file that is not there is told" 2 "$dir" smoke_run
because "there is no file none.apk"
# Without ADB, and with none in PATH.
sdk="$(fresh smoke-home)/Library/Android/sdk/platform-tools"
mkdir -p "$sdk"
printf '#!/usr/bin/env bash\necho "adb of Android Studio"\n' >"$sdk/adb"
chmod +x "$sdk/adb"
smoke_home() {
  env -u ADB -u ANDROID_HOME HOME="${sdk%/Library/*}" PATH=/usr/bin:/bin "$(command -v python3)" -I "$smoke_test" app.apk
}
expect "smoke test: it finds the adb of Android Studio on a Mac" 2 "$dir" smoke_home
because "got 'adb of Android Studio'"
unset sdk
for smoke_serial in R5CT1234567 "error: more than one device/emulator"; do
  ADB_SERIAL="$smoke_serial" expect "smoke test: nothing is removed from '$smoke_serial'" 2 "$dir" smoke_run
  because "got '$smoke_serial'"
  if grep -q install "$dir/calls"; then
    echo "FAIL:   ... but it touched an app"
    failures=$((failures + 1))
  fi
done

# --- ios-needed.sh -----------------------------------------------------------

ios_needed="$tool_dir/ios-needed.sh"
dir="$(fresh ios-needed)"
# needs <expected answer> <name> <path...>: the answer for these changed paths
needs() {
  local expected="$1" name="$2"
  shift 2
  printf '%s\n' "$@" >"$dir/paths"
  # shellcheck disable=SC2016 # $1 expands in the inner sh, not here
  expect "ios-needed: $name" 0 "$dir" sh -c '"$1" - <paths' sh "$ios_needed"
  because "ios=$expected"
}
needs false "documentation only skips the job" README.md docs/adr/0001-x.md tool/README.md
needs false "Android, unit tests and agent files skip it" android/app/build.gradle.kts test/app_test.dart .claude/agents/ci.md
needs false "repository metadata skips it" .github/dependabot.yml .github/CODEOWNERS .yamllint.yml LICENSES/MIT.txt
needs true "a Dart change needs it" docs/x.md lib/app.dart
needs true "a native iOS change needs it" ios/Runner/AppDelegate.swift
needs true "the integration test needs it" integration_test/app_test.dart
needs true "a fixture that the Swift tests read needs it" test/fixtures/surfaces/surface_content_file.json
needs true "Markdown that may be bundled needs it" assets/dataset/README.md
needs true "the workflow needs it" .github/workflows/ci.yml
needs true "a script needs it" tool/ios-integration-test.sh
needs true "pubspec.lock needs it" pubspec.lock
needs true "an unknown path needs it" some-new-file
needs true "no changed path at all runs the job" ""

dir="$(fresh ios-needed-git)"
git -C "$dir" init -q
git -C "$dir" -c user.name=t -c user.email=t@t commit -q --allow-empty -m base
mkdir -p "$dir/lib" "$dir/docs"
echo "x" >"$dir/lib/a.dart"
git -C "$dir" add -A
git -C "$dir" -c user.name=t -c user.email=t@t commit -q -m one
git -C "$dir" mv lib/a.dart docs/a.md
git -C "$dir" -c user.name=t -c user.email=t@t commit -q -m move
expect "ios-needed: moving a file out of lib/ needs the job" 0 "$dir" "$ios_needed" HEAD^
because "ios=true"
echo "more" >>"$dir/docs/a.md"
git -C "$dir" -c user.name=t -c user.email=t@t commit -q -am docs
expect "ios-needed: a later docs-only commit skips it" 0 "$dir" "$ios_needed" HEAD^
because "ios=false"
expect "ios-needed: a base git does not know runs the job" 0 "$dir" "$ios_needed" no-such-ref
because "ios=true"
expect "ios-needed: no argument is refused" 2 "$dir" "$ios_needed"

# --- check-generated-sources.sh ------------------------------------------------

generated_sources="$tool_dir/check-generated-sources.sh"

# generated_repo <name>: a git repository with lib/a.dart and its tracked part
generated_repo() {
  local dir
  dir="$(fresh "$1")"
  mkdir -p "$dir/lib" "$dir/test"
  printf "part 'a.g.dart';\n" >"$dir/lib/a.dart"
  printf "// GENERATED CODE\n\npart of 'a.dart';\n" >"$dir/lib/a.g.dart"
  git -C "$dir" init -q
  git -C "$dir" add .
  echo "$dir"
}

dir="$(generated_repo generated-ok)"
printf "part 'b.g.dart';\n" >"$dir/test/b.dart"
printf "part of \"b.dart\";\n" >"$dir/test/b.g.dart"
git -C "$dir" add .
expect "generated: parts in lib and test with their sources pass" 0 "$dir" "$generated_sources"
because "2 tracked *.g.dart file(s)"

dir="$(generated_repo generated-stale)"
git -C "$dir" rm -q --cached lib/a.dart
rm "$dir/lib/a.dart"
expect "generated: a tracked part whose source was deleted fails" 1 "$dir" "$generated_sources"
because "lib/a.g.dart is part of a.dart, which does not exist"

dir="$(generated_repo generated-stale-test)"
printf "part of 'gone.dart';\n" >"$dir/test/gone.g.dart"
git -C "$dir" add .
expect "generated: a stale part outside lib fails" 1 "$dir" "$generated_sources"
because "test/gone.g.dart is part of gone.dart"

dir="$(generated_repo generated-no-part-of)"
printf "// GENERATED CODE\n" >"$dir/lib/a.g.dart"
expect "generated: a part without part of fails" 1 "$dir" "$generated_sources"
because "lib/a.g.dart has no part of"

dir="$(generated_repo generated-part-removed)"
printf "// The part directive was removed.\n" >"$dir/lib/a.dart"
git -C "$dir" add .
expect "generated: a part whose source no longer declares it fails" 1 "$dir" "$generated_sources"
because "lib/a.g.dart is part of a.dart, which no longer declares it (part 'a.g.dart';)"

dir="$(generated_repo generated-untracked)"
printf "part of 'gone.dart';\n" >"$dir/lib/gone.g.dart"
expect "generated: an untracked orphan is left to the untracked-file check" 0 "$dir" "$generated_sources"

# --- check-l10n.py -----------------------------------------------------------

l10n=(python3 -I "$tool_dir/check-l10n.py" l10n app_en.arb lib)

# arb <file> <json>: one ARB file in the fixture's l10n directory
arb() {
  mkdir -p "$(dirname "$1")"
  printf '%s\n' "$2" >"$1"
}
# l10n_fixture <name>: a passing project with one message and one plural
l10n_fixture() {
  local dir
  dir="$(fresh "$1")"
  arb "$dir/l10n/app_en.arb" '{"@@locale": "en", "hello": "Hello", "@hello": {"description": "Greeting."},
"items": "{count, plural, =1{Done} other{{count} items}}", "@items": {"description": "Items.", "placeholders": {"count": {"type": "int"}}}}'
  arb "$dir/l10n/app_es.arb" '{"@@locale": "es", "hello": "Hola", "items": "{count, plural, =1{Hecho} other{{count} elementos}}"}'
  mkdir -p "$dir/lib/l10n/generated"
  printf "Widget f() => Text(l10n.hello);\n" >"$dir/lib/ok.dart"
  printf "Widget g() => Text('Generated is skipped');\n" >"$dir/lib/l10n/generated/app_localizations.dart"
  echo "$dir"
}

dir="$(l10n_fixture l10n-ok)"
expect "l10n: complete translations and no literal pass" 0 "$dir" "${l10n[@]}"
expect "l10n: the app itself passes" 0 "$repo_dir" python3 -I "$tool_dir/check-l10n.py"

dir="$(l10n_fixture l10n-missing)"
arb "$dir/l10n/app_es.arb" '{"@@locale": "es", "items": "{count, plural, other{{count} elementos}}"}'
expect "l10n: a key missing in Spanish fails" 1 "$dir" "${l10n[@]}"
because "app_es.arb: missing hello"

dir="$(l10n_fixture l10n-extra)"
arb "$dir/l10n/app_es.arb" '{"hello": "Hola", "items": "{count, plural, other{{count} elementos}}", "bye": "Adiós"}'
expect "l10n: a key only in Spanish fails" 1 "$dir" "${l10n[@]}"
because "bye is not in app_en.arb"

dir="$(l10n_fixture l10n-placeholder)"
arb "$dir/l10n/app_es.arb" '{"hello": "Hola", "items": "{n, plural, other{varios elementos}}"}'
expect "l10n: a translation that drops a placeholder fails" 1 "$dir" "${l10n[@]}"
because "items uses placeholders []"

dir="$(l10n_fixture l10n-description)"
arb "$dir/l10n/app_en.arb" '{"hello": "Hello", "items": "{count, plural, other{{count} items}}", "@items": {"description": "Items."}}'
expect "l10n: a template message without a description fails" 1 "$dir" "${l10n[@]}"
because "hello has no @hello description"

# l10n_source <name>: a passing fixture plus lib/case.dart read from stdin
l10n_source() {
  local dir
  dir="$(l10n_fixture "$1")"
  cat >"$dir/lib/case.dart"
  echo "$dir"
}

dir="$(l10n_source l10n-text <<'DART'
Widget f() => Text("Hard-coded");
DART
)"
expect "l10n: a Text with a literal fails" 1 "$dir" "${l10n[@]}"
because "case.dart:1: user-facing string literal \"Hard-coded\""

dir="$(l10n_source l10n-text-multiline <<'DART'
Widget f() => const Text(
  'Hard-coded',
  textAlign: TextAlign.center,
);
DART
)"
expect "l10n: a literal on the line after Text( fails" 1 "$dir" "${l10n[@]}"
because "case.dart:2: user-facing string literal 'Hard-coded'"

dir="$(l10n_source l10n-named-multiline <<'DART'
Widget f() => Tooltip(
  message:
      'Add an entry',
  child: child,
);
DART
)"
expect "l10n: a literal on the line after message: fails" 1 "$dir" "${l10n[@]}"
because "case.dart:3: user-facing string literal 'Add an entry'"

dir="$(l10n_source l10n-selectable <<'DART'
Widget f() => SelectableText('Copy me');
DART
)"
expect "l10n: a SelectableText literal fails" 1 "$dir" "${l10n[@]}"
because "'Copy me'"

dir="$(l10n_source l10n-triple <<'DART'
Widget f() => Text('''Triple quoted''');
Widget g() => Text(
  """
  Also triple""",
);
DART
)"
expect "l10n: triple-quoted literals fail" 1 "$dir" "${l10n[@]}"
because "case.dart:1: user-facing string literal '''Triple quoted'''"
because "case.dart:3: user-facing string literal \"\"\""

dir="$(l10n_source l10n-rich <<'DART'
Widget f() => Text.rich(TextSpan(text: 'Rich text'));
DART
)"
expect "l10n: a TextSpan text literal in Text.rich fails" 1 "$dir" "${l10n[@]}"
because "'Rich text'"

dir="$(l10n_source l10n-named <<'DART'
final a = IconButton(tooltip: 'Add', onPressed: null, icon: x);
DART
)"
expect "l10n: a tooltip literal fails" 1 "$dir" "${l10n[@]}"
because "'Add'"

dir="$(l10n_source l10n-raw <<'DART'
final a = Semantics(label: r'Journal');
DART
)"
expect "l10n: a raw semantics label literal fails" 1 "$dir" "${l10n[@]}"
because "r'Journal'"

dir="$(l10n_source l10n-ignore-in-string <<'DART'
final a = Text('Visible // l10n-ignore: inside the literal');
final b = Text('Visible'); final c = '// l10n-ignore: inside another string';
DART
)"
expect "l10n: an l10n-ignore marker inside a string does not count" 1 "$dir" "${l10n[@]}"
because "case.dart:1:"
because "case.dart:2:"

dir="$(l10n_source l10n-ignore-in-interpolation <<'DART'
Widget f() => Text('Hello ${x // l10n-ignore: inside an interpolation
}');
DART
)"
expect "l10n: an l10n-ignore marker inside an interpolation does not count" 1 "$dir" "${l10n[@]}"
because "case.dart:1: user-facing string literal 'Hello"

dir="$(l10n_source l10n-ternary <<'DART'
Widget f() => Text(on ? 'On' : 'Off');
DART
)"
expect "l10n: both branches of a ternary fail" 1 "$dir" "${l10n[@]}"
because "user-facing string literal 'On'"
because "user-facing string literal 'Off'"

dir="$(l10n_source l10n-concatenation <<'DART'
Widget f() => Text('' + 'Hello');
DART
)"
expect "l10n: a literal after an empty one and + fails" 1 "$dir" "${l10n[@]}"
because "user-facing string literal 'Hello'"

dir="$(l10n_source l10n-adjacent-multiline <<'DART'
Widget f() => Text(''
    'Hello');
DART
)"
expect "l10n: an adjacent literal on the next line fails" 1 "$dir" "${l10n[@]}"
because "case.dart:2: user-facing string literal 'Hello'"

dir="$(l10n_source l10n-adjacent <<'DART'
Widget f() => Text('1. ' 'Hello');
DART
)"
expect "l10n: an adjacent literal after a digits-only one fails" 1 "$dir" "${l10n[@]}"
because "user-facing string literal 'Hello'"

dir="$(l10n_source l10n-after-named <<'DART'
Widget f() => Text(key: k, 'Hello');
DART
)"
expect "l10n: a positional literal after a named argument fails" 1 "$dir" "${l10n[@]}"
because "user-facing string literal 'Hello'"

dir="$(l10n_source l10n-space-before-paren <<'DART'
Widget f() => Text ('Hello');
DART
)"
expect "l10n: a literal after Text and a space fails" 1 "$dir" "${l10n[@]}"
because "user-facing string literal 'Hello'"

dir="$(l10n_source l10n-switch <<'DART'
Widget f(Shape s) => Text(switch (s) {
  Circle() => 'Hello',
  _ => 'Bye',
});
DART
)"
expect "l10n: the arm values of a switch expression fail" 1 "$dir" "${l10n[@]}"
because "case.dart:2: user-facing string literal 'Hello'"
because "case.dart:3: user-facing string literal 'Bye'"

dir="$(l10n_source l10n-grouping <<'DART'
Widget f() => Text(('Hello'));
DART
)"
expect "l10n: a literal in grouping parentheses fails" 1 "$dir" "${l10n[@]}"
because "user-facing string literal 'Hello'"

dir="$(l10n_source l10n-grouped-branch <<'DART'
Widget f() => Text(on ? ('On') : 'Off');
DART
)"
expect "l10n: a grouped ternary branch fails" 1 "$dir" "${l10n[@]}"
because "user-facing string literal 'On'"
because "user-facing string literal 'Off'"

dir="$(l10n_source l10n-nested-ternary <<'DART'
final a = IconButton(tooltip: a ? 'A' : (b ? 'B' : 'C'), onPressed: null, icon: x);
DART
)"
expect "l10n: every branch of a grouped nested ternary fails" 1 "$dir" "${l10n[@]}"
because "user-facing string literal 'A'"
because "user-facing string literal 'B'"
because "user-facing string literal 'C'"

dir="$(l10n_source l10n-grouped-closure <<'DART'
Widget f() => Text((() => 'Called')());
DART
)"
expect "l10n: the body of a closure in grouping parentheses fails" 1 "$dir" "${l10n[@]}"
because "user-facing string literal 'Called'"

dir="$(l10n_source l10n-nested-switch <<'DART'
Widget f(A a, B b) => Text(switch (a) {
  A1() => switch (b) {
    B1() => 'Inner',
    _ => 'Other',
  },
  _ => 'Outer',
});
DART
)"
expect "l10n: the arm values of a nested switch expression fail" 1 "$dir" "${l10n[@]}"
because "case.dart:3: user-facing string literal 'Inner'"
because "case.dart:4: user-facing string literal 'Other'"
because "case.dart:6: user-facing string literal 'Outer'"

dir="$(l10n_source l10n-one-ignore-per-line <<'DART'
final a = Text(on ? 'On' : 'Off'); // l10n-ignore: one comment covers both
DART
)"
expect "l10n: one l10n-ignore comment covers every literal on its line" 0 "$dir" "${l10n[@]}"

dir="$(l10n_source l10n-ignore-empty <<'DART'
final a = Text('Zadrya'); // l10n-ignore:
final b = Text('Zadrya'); // l10n-ignore:   
DART
)"
expect "l10n: an l10n-ignore marker without a reason does not count" 1 "$dir" "${l10n[@]}"
because "case.dart:1:"
because "case.dart:2:"

dir="$(l10n_source l10n-ignore-other-line <<'DART'
// l10n-ignore: on the line above, not on the line of the literal
final a = Text('Zadrya');
DART
)"
expect "l10n: an l10n-ignore marker on another line does not count" 1 "$dir" "${l10n[@]}"
because "case.dart:2:"

dir="$(l10n_source l10n-allowed <<'DART'
final a = Text('${count}');
final b = Text('$count');
final c = Text('');
final d = Text('12:30');
// Text('a line comment')
/* Text('a block comment /* nested */ still a comment') */
final e = 'Text("inside a string")';
final f = Text('Zadrya'); // l10n-ignore: brand name
final g = Text(
  'Zadrya', // l10n-ignore: brand name
);
final h = Text(l10n.title, semanticsLabel: l10n.label);
final i = Text('${l10n.count} · ${l10n.unit}');
final j = Text(DateFormat('HH:mm').format(time), key: const Key('time'));
final k = Text(l10n.title, style: style.copyWith(fontFamily: 'Inter'));
final l = Text(on ? l10n.on : l10n.off, textAlign: TextAlign.end);
final m = cond ? title : 'x';
final n = Text('${count}', semanticsLabel: l10n.countLabel(count));
final o = Text(switch (code) { 'es' => l10n.spanish, _ => l10n.english });
final p = Text(['a', 'b'][index]);
final q = Text(names['key'] ?? l10n.unknown);
final r = Text(format<String>('pattern'), maxLines: (lines));
final s = Text(fn!('argument'));
final t = Text(() { return l10n.title; }('argument'));
final u = Text(switch (role) {
  String v when v == 'admin' => l10n.admin,
  _ => l10n.user,
});
final v = Text(() {
  switch (role) {
    case 'admin':
      return l10n.admin;
  }
  return l10n.user;
}());
Widget w(String role) {
  switch (role) {
    case 'admin':
      return Text(l10n.admin);
    default:
      return Text(l10n.user);
  }
}
DART
)"
expect "l10n: interpolations, digits, comments, strings and l10n-ignore pass" 0 "$dir" "${l10n[@]}"

dir="$(l10n_fixture l10n-alone)"
rm "$dir/l10n/app_es.arb"
expect "l10n: a template with no translation fails" 1 "$dir" "${l10n[@]}"
because "no translation next to app_en.arb"
printf 'not json\n' >"$dir/l10n/app_es.arb"
expect "l10n: an ARB file that is not JSON is an error" 1 "$dir" "${l10n[@]}"
because "cannot read"

# --- affected-tests.py and test-affected.sh -------------------------------------

affected_py="$tool_dir/affected-tests.py"
test_affected="$tool_dir/test-affected.sh"

# A package `app` with a small import graph: b imports a, a_test imports b
# (so a reaches it transitively), c_test imports c by a relative path, d_test
# reaches a through a helper, io_test imports io, whose conditional import
# names real.dart, q_test imports q, which has a hand-written part, and
# read_test reads ios/Runner/X.swift and names docs/x.md only in a comment,
# d_test also imports the shared helper pump_app.
affected_fixture() {
  local dir
  dir="$(fresh "$1")"
  mkdir -p "$dir/lib/l10n" "$dir/test/helpers" "$dir/test/goldens" "$dir/test/fixtures" \
    "$dir/integration_test" "$dir/ios/Runner" "$dir/docs" "$dir/assets"
  printf 'name: app\n' >"$dir/pubspec.yaml"
  printf 'class A {}\n' >"$dir/lib/a.dart"
  printf "import 'package:app/a.dart'\n    show A;\n" >"$dir/lib/b.dart"
  printf 'class C {}\n' >"$dir/lib/c.dart"
  printf "import 'stub.dart'\n    if (dart.library.io) 'real.dart';\n" >"$dir/lib/io.dart"
  printf '// stub\n' >"$dir/lib/stub.dart"
  printf '// real\n' >"$dir/lib/real.dart"
  printf "part 'q_part.dart';\npart 'q.g.dart';\n" >"$dir/lib/q.dart"
  printf "part of 'q.dart';\n" >"$dir/lib/q_part.dart"
  printf "part of 'q.dart';\n" >"$dir/lib/q.g.dart"
  printf "export 'package:app/a.dart';\n" >"$dir/lib/unused.dart"
  printf '{}\n' >"$dir/lib/l10n/app_en.arb"
  printf "import 'package:app/b.dart';\n" >"$dir/test/a_test.dart"
  printf "import '../lib/c.dart';\n" >"$dir/test/c_test.dart"
  printf "import 'package:app/a.dart';\n" >"$dir/test/helpers/fake.dart"
  printf "import 'helpers/fake.dart';\nimport 'pump_app.dart';\n" >"$dir/test/d_test.dart"
  printf "import \"package:app/io.dart\";\n" >"$dir/test/io_test.dart"
  printf "import 'package:app/q.dart';\n" >"$dir/test/q_test.dart"
  printf "// docs/x.md\nfinal f = File('ios/Runner/X.swift');\n" >"$dir/test/read_test.dart"
  printf "import 'package:app/a.dart';\n" >"$dir/test/pump_app.dart"
  printf '// goldens\n' >"$dir/test/goldens/g_test.dart"
  printf "import 'package:app/c.dart';\n" >"$dir/integration_test/app_test.dart"
  echo "$dir"
}

# selects <name> <expected output> <changed path...>: the selection printed
# for those changes, compared with the expected lines
selects() {
  local name="$1" expected="$2" status=0
  shift 2
  printf '%s\0' "$@" | (cd "$dir" && python3 -I "$affected_py") >"$work/out" 2>"$work/err" || status=$?
  if [[ "$status" -eq 0 && "$(cat "$work/out")" == "$expected" ]]; then
    echo "ok: $name"
  else
    echo "FAIL: $name (status $status), expected:"
    printf '%s\n' "$expected" | sed 's/^/    /'
    echo "  got:"
    sed 's/^/    /' "$work/out" "$work/err"
    failures=$((failures + 1))
  fi
}

dir="$(affected_fixture affected)"
selects "affected: a library runs the tests that import it, directly, transitively or through a helper" \
  "$(printf 'test/a_test.dart\ntest/d_test.dart')" lib/a.dart
selects "affected: a relative import counts" "test/c_test.dart" lib/c.dart
selects "affected: both files of a conditional import count" "test/io_test.dart" lib/real.dart
selects "affected: a hand-written part runs the tests of its library" "test/q_test.dart" lib/q_part.dart
selects "affected: a test helper runs the tests that import it" "test/d_test.dart" test/helpers/fake.dart
selects "affected: a test runs itself" "test/c_test.dart" test/c_test.dart
selects "affected: a deleted test runs nothing" "" test/gone_test.dart
selects "affected: a library no test reaches runs nothing" "" lib/unused.dart
selects "affected: an integration test runs no unit test" "" integration_test/app_test.dart
selects "affected: docs, Markdown, workflows and scripts run nothing" "" \
  docs/x.md README.md .github/workflows/ci.yml scripts/x.sh tool/x.sh lefthook.yml
selects "affected: a native file a test reads runs that test" "test/read_test.dart" ios/Runner/X.swift
selects "affected: a native file no test reads runs nothing" "" ios/Runner/Other.swift
selects "affected: a golden image runs the tests next to it" "test/goldens/g_test.dart" test/goldens/g.png
selects "affected: several changes run the union" \
  "$(printf 'test/c_test.dart\ntest/io_test.dart')" lib/c.dart docs/x.md lib/stub.dart
for global in pubspec.yaml pubspec.lock analysis_options.yaml dart_test.yaml Makefile .fvmrc \
  lib/l10n/app_en.arb lib/q.g.dart test/pump_app.dart test/flutter_test_config.dart \
  test/fixtures/cases.json assets/data.json drift_schemas/app_database/v1.json; do
  selects "affected: $global runs every test" "all" "$global"
done
selects "affected: a global input wins over docs and libraries" "all" docs/x.md lib/c.dart pubspec.yaml
selects "affected: a file it does not understand runs every test" "all" somewhere/else.txt
selects "affected: a non-Dart file in lib runs every test" "all" lib/data.json
selects "affected: no change runs nothing" ""
printf "final f = File('ios/Runner/Shared.swift');\n" >"$dir/test/helpers/reader.dart"
selects "affected: a file a shared helper reads runs every test" "all" ios/Runner/Shared.swift
rm "$dir/pubspec.yaml"
selects "affected: no package name runs every test" "all" lib/c.dart

# Flutter compiles every flutter_test_config.dart into the tests below it
# without an import, so a library it reaches can affect every test.
dir="$(affected_fixture affected-config)"
printf "import 'package:app/a.dart';\n" >"$dir/test/flutter_test_config.dart"
selects "affected: a library the test config imports runs every test" "all" lib/a.dart
printf "import 'package:app/b.dart';\n" >"$dir/test/flutter_test_config.dart"
selects "affected: a library the test config reaches transitively runs every test" "all" lib/a.dart
selects "affected: a library the test config does not reach still runs only its tests" "test/c_test.dart" lib/c.dart
mkdir -p "$dir/test/sub"
printf '// nested\n' >"$dir/test/sub/flutter_test_config.dart"
selects "affected: a nested test config runs every test" "all" test/sub/flutter_test_config.dart
dir="$(affected_fixture affected-orphan)"
printf "import 'package:app/c.dart';\n" >"$dir/test/helpers/loader.dart"
selects "affected: a library a helper no test imports reaches runs every test" "all" lib/c.dart

# Files no test names can still be read through their directory.
dir="$(affected_fixture affected-directory)"
printf "final d = Directory('ios/Runner');\n" >"$dir/test/list_test.dart"
selects "affected: a test naming the parent directory runs every test" "all" ios/Runner/Other.swift
printf "final d = Directory('ios/');\n" >"$dir/test/list_test.dart"
selects "affected: a test naming a higher parent directory runs every test" "all" ios/Runner/Other.swift
printf "final f = File('ios/\$name');\n" >"$dir/test/list_test.dart"
selects "affected: a path interpolated into the directory runs every test" "all" ios/Runner/Other.swift
printf "final f = File('\$root/docs/\$name');\n" >"$dir/test/list_test.dart"
selects "affected: a path built under the directory runs every test" "all" docs/y.md
selects "affected: a test reaching another directory leaves this one alone" "" ios/Runner/Other.swift
printf "final d = Directory.current.listSync(recursive: true);\n" >"$dir/test/list_test.dart"
selects "affected: a walk from the repository root runs every test for docs" "all" README.md
printf "final d = Directory('.');\n" >"$dir/test/list_test.dart"
selects "affected: Directory('.') runs every test for docs" "all" docs/x.md

# The wrapper, on a git repository with a fake flutter that records its
# arguments and exits with FLUTTER_STATUS.
dir="$(affected_fixture affected-wrapper)"
# The stub and its log live outside the repository, which they would change.
stub="$(fresh affected-stub)"
cat >"$stub/flutter" <<'STUB'
#!/usr/bin/env bash
echo "$*" >>"$CALLS"
exit "${FLUTTER_STATUS:-0}"
STUB
chmod +x "$stub/flutter"
run_affected() {
  rm -f "$stub/calls"
  CALLS="$stub/calls" FLUTTER="$stub/flutter" "$test_affected" --exclude-tags golden
}
called() { # <expected flutter arguments, empty for no call>
  local got=""
  [[ -f "$stub/calls" ]] && got="$(cat "$stub/calls")"
  if [[ "$got" != "$1" ]]; then
    echo "FAIL:   ... but flutter was called with '${got}', expected '$1'"
    failures=$((failures + 1))
  fi
}
git -C "$dir" init -q
expect "test-affected: a repository with no commit runs every test" 0 "$dir" run_affected
called "test --exclude-tags golden"
git -C "$dir" add .
git -C "$dir" -c user.name=t -c user.email=t@example.com commit -q -m init
expect "test-affected: no change runs nothing" 0 "$dir" run_affected
because "no Flutter test is affected"
called ""
echo "more" >>"$dir/docs/x.md"
expect "test-affected: a docs change runs nothing" 0 "$dir" run_affected
called ""
echo "// staged" >>"$dir/lib/c.dart"
git -C "$dir" add lib/c.dart
echo "// unstaged" >>"$dir/lib/stub.dart"
expect "test-affected: staged and unstaged changes run their tests, after the options" 0 "$dir" run_affected
because "running 2 affected test file(s)"
called "test --exclude-tags golden test/c_test.dart test/io_test.dart"
git -C "$dir" mv lib/a.dart lib/a2.dart
expect "test-affected: a rename counts its old path" 0 "$dir" run_affected
called "test --exclude-tags golden test/a_test.dart test/c_test.dart test/d_test.dart test/io_test.dart"
FLUTTER_STATUS=1 expect "test-affected: a failing test fails" 1 "$dir" run_affected
FLUTTER_STATUS=79 expect "test-affected: tests all excluded by a tag pass" 0 "$dir" run_affected
because "the options exclude every affected test"
echo "# more" >>"$dir/pubspec.yaml"
expect "test-affected: a global change runs every test" 0 "$dir" run_affected
because "running every test"
called "test --exclude-tags golden"
FLUTTER_STATUS=79 expect "test-affected: no test at all is still an error in the full run" 79 "$dir" run_affected
git -C "$dir" checkout -q -- pubspec.yaml
printf '#!/usr/bin/env bash\nexit 3\n' >"$stub/python3"
chmod +x "$stub/python3"
crashing_selector() { PATH="$stub:$PATH" run_affected; }
expect "test-affected: a crashing selection runs every test" 0 "$dir" crashing_selector
because "the test selection failed, running every test"
called "test --exclude-tags golden"
rm "$stub/python3"

# --- pwj_fixtures.py ---------------------------------------------------------

expect "pwj_fixtures: the committed fixtures are what the script writes" 0 "$repo_dir" \
  python3 -I "$tool_dir/pwj_fixtures.py" --check
dir="$(fresh pwj)"
mkdir -p "$dir/tool" "$dir/test/fixtures/backup/pwj"
cp "$tool_dir/pwj_fixtures.py" "$dir/tool/"
cp "$repo_dir"/test/fixtures/backup/pwj/*.json "$dir/test/fixtures/backup/pwj/"
printf '\n' >>"$dir/test/fixtures/backup/pwj/empty-journal.json"
expect "pwj_fixtures: a changed fixture fails the check" 1 "$dir" \
  python3 -I tool/pwj_fixtures.py --check
because "empty-journal.json"

# --- render-icons.py ---------------------------------------------------------

icon_set=ios/Runner/Assets.xcassets/AppIcon.appiconset
render_icons() { python3 -I "$tool_dir/render-icons.py" "$@"; }
dir="$(fresh icons)"
mkdir -p "$dir/design" "$dir/ios/Runner" "$dir/assets" "$dir/android/app/src/main/res"
cp -R "$repo_dir/design/app-icon" "$dir/design/"
cp -R "$repo_dir/ios/Runner/Assets.xcassets" "$dir/ios/Runner/"
cp -R "$repo_dir/assets/app_icon" "$dir/assets/"
cp -R "$repo_dir/android/app/src/main/res/drawable" "$dir/android/app/src/main/res/"
expect "render-icons: the committed icons are what the script renders" 0 "$dir" \
  render_icons --check
python3 -I - "$dir/$icon_set/AppIcon.png" <<'PYTHON'
import struct, sys, zlib
data = open(sys.argv[1], "rb").read()
at = data.index(b"IDAT") - 4
size = struct.unpack(">I", data[at : at + 4])[0]
body = zlib.compress(zlib.decompress(data[at + 8 : at + 8 + size]), 1)
crc = struct.pack(">I", zlib.crc32(b"IDAT" + body))
packed = struct.pack(">I", len(body)) + b"IDAT" + body + crc
open(sys.argv[1], "wb").write(data[:at] + packed + data[at + 12 + size :])
PYTHON
expect "render-icons: another compression of the same pixels passes" 0 "$dir" \
  render_icons --check
printf 'x' >>"$dir/$icon_set/AppIcon.png"
expect "render-icons: bytes after the end of a PNG fail the check" 1 "$dir" render_icons --check
because "AppIcon.png is not what design/app-icon/ gives"
for cut in 1 12; do
  cp "$repo_dir/$icon_set/AppIcon.png" "$dir/$icon_set/"
  python3 -I -c 'import os, sys
size = os.path.getsize(sys.argv[1])
os.truncate(sys.argv[1], size - int(sys.argv[2]))' "$dir/$icon_set/AppIcon.png" "$cut"
  expect "render-icons: a PNG without its last $cut byte(s) fails the check" 1 "$dir" \
    render_icons --check
  because "AppIcon.png is not what design/app-icon/ gives"
done
for at in 1 13; do
  cp "$repo_dir/$icon_set/AppIcon.png" "$dir/$icon_set/"
  python3 -I -c 'import sys
data = bytearray(open(sys.argv[1], "rb").read())
data[-int(sys.argv[2])] ^= 1
open(sys.argv[1], "wb").write(data)' "$dir/$icon_set/AppIcon.png" "$at"
  expect "render-icons: a wrong checksum, $at byte(s) from the end, fails the check" 1 "$dir" \
    render_icons --check
  because "AppIcon.png is not what design/app-icon/ gives"
done
cp "$dir/$icon_set/AppIcon-tinted.png" "$dir/$icon_set/AppIcon.png"
expect "render-icons: a replaced PNG fails the check" 1 "$dir" render_icons --check
because "AppIcon.png is not what design/app-icon/ gives"
expect "render-icons: rendering writes the icons again" 0 "$dir" render_icons
because "wrote $icon_set/AppIcon.png"
expect "render-icons: and then the check passes" 0 "$dir" render_icons --check
rm "$dir/$icon_set/AppIcon-dark.png"
expect "render-icons: a missing PNG fails the check" 1 "$dir" render_icons --check
because "AppIcon-dark.png"
expect "render-icons: rendering writes it again" 0 "$dir" render_icons
because "wrote $icon_set/AppIcon-dark.png"
sed -i.bak 's/#D4A84A/#D4A84B/' "$dir/design/app-icon/main.svg"
rm "$dir/design/app-icon/main.svg.bak"
expect "render-icons: a changed source makes its files stale" 1 "$dir" render_icons --check
because "AppIcon.png"
because "ic_launcher_foreground.xml"
sed -i.bak 's/<path id="sun"/<path id="sun" opacity="0.5"/' "$dir/design/app-icon/blue.svg"
rm "$dir/design/app-icon/blue.svg.bak"
expect "render-icons: what it cannot draw is an error, also in an alternate" 1 "$dir" \
  render_icons --check
because "blue.svg: filled path with"
cp "$repo_dir/design/app-icon/blue.svg" "$dir/design/app-icon/"
sed -i.bak 's/<path id="horizon"/<path id="horizon" fill-opacity="0.5"/' "$dir/design/app-icon/gold.svg"
rm "$dir/design/app-icon/gold.svg.bak"
expect "render-icons: only a filled path can be faded" 1 "$dir" render_icons --check
because "gold.svg: stroked path with"
cp "$repo_dir/design/app-icon/gold.svg" "$dir/design/app-icon/"
sed -i.bak 's/ fill-opacity="0.3"/ fill-opacity="1.5"/' "$dir/design/app-icon/monochrome.svg"
rm "$dir/design/app-icon/monochrome.svg.bak"
expect "render-icons: an opacity above 1 is an error" 1 "$dir" render_icons --check
because "monochrome.svg: filled path with"
cp "$repo_dir/design/app-icon/monochrome.svg" "$dir/design/app-icon/"
sed -i.bak 's/id="hill"/id="hill" fill-opacity="0.5"/' "$dir/design/app-icon/main.svg"
rm "$dir/design/app-icon/main.svg.bak"
expect "render-icons: rendering a faded hill" 0 "$dir" render_icons
expect "render-icons: a faded fill keeps its opacity on Android" 0 "$dir" \
  grep -q 'android:fillAlpha="0.5"' android/app/src/main/res/drawable/ic_launcher_foreground.xml
expect "render-icons: draws an image of any source" 0 "$dir" \
  render_icons --png monochrome 16 faded.png
last_alpha() {
  python3 -I -c 'import sys, zlib
data = open(sys.argv[1], "rb").read()
at = data.index(b"IDAT")
size = int.from_bytes(data[at - 4 : at], "big")
print("alpha", zlib.decompress(data[at + 4 : at + 4 + size])[-1])' "$1"
}
expect "render-icons: a faded fill keeps its opacity in an image" 0 "$dir" last_alpha faded.png
because "alpha 77"

# --- ios-native-test.sh ------------------------------------------------------
#
# A stubbed xcrun lists one iPhone, and a stubbed xcodebuild prints the lines
# Xcode does: $PASSED cases that passed, and what $LAST says after them.

dir="$(fresh ios-native)"
cat >"$dir/xcrun" <<'STUB'
#!/usr/bin/env bash
echo '{"devices": {"com.apple.CoreSimulator.SimRuntime.iOS-26-1": [{"name": "iPhone 17", "udid": "U"}]}}'
STUB
cat >"$dir/xcodebuild" <<'STUB'
#!/usr/bin/env bash
echo "app group: resolved"
for ((i = 1; i <= PASSED; i++)); do echo "Test Case '-[RunnerTests.ATests test$i]' passed (0.001 seconds)."; done
printf '%b' "${LAST:-}"
STUB
chmod +x "$dir/xcrun" "$dir/xcodebuild"
ios_native() { # <cases that passed> [last lines]
  env -u MIN_TESTS PATH="$dir:$PATH" RUNNER_TEMP="$dir" PASSED="$1" LAST="${2:-}" "$tool_dir/ios-native-test.sh"
}
skip_name="-[RunnerTests.LiveActivityTests testOne]"
skip_reason="/src/LiveActivityTests.swift:9: $skip_name : Test skipped - the system starts none: refused\n"
skip_line="Test Case '$skip_name' skipped (0.010 seconds).\n"
expect "ios-native: all tests passed" 0 "$dir" ios_native 99 "\t Executed 99 tests, with 0 failures (0 unexpected) in 1.0 (1.1) seconds\n"
because "RunnerTests passed: 99 test cases"
because "Executed 99 tests, with 0 failures"
expect "ios-native: one lost line is no failure" 0 "$dir" ios_native 98
expect "ios-native: fewer tests than the minimum fail" 1 "$dir" ios_native 97
because "expected at least 98 passing"
expect "ios-native: a skipped test fails, with its name and reason" 1 "$dir" ios_native 98 "$skip_reason$skip_line"
because "error: skipped: $skip_name: the system starts none: refused"
expect "ios-native: a skipped test fails also with enough others" 1 "$dir" ios_native 99 "$skip_line"
because "error: skipped: $skip_name: the log gives no reason"
expect "ios-native: a skip that only the totals tell fails" 1 "$dir" ios_native 98 \
  "\t Executed 99 tests, with 1 test skipped and 0 failures (0 unexpected) in 1.0 (1.1) seconds\n"
because "a test the log does not name"
# As the sed of macOS does at a line that is not valid UTF-8.
mkdir "$dir/bad"
printf '#!/bin/sh\necho "sed: RE error: illegal byte sequence" >&2\nexit 1\n' >"$dir/bad/sed"
chmod +x "$dir/bad/sed"
ios_native_without_sed() { PATH="$dir/bad:$PATH" ios_native "$@"; }
expect "ios-native: a sed that fails is no failure of the tests" 0 "$dir" ios_native_without_sed 99
because "RunnerTests passed: 99 test cases"
expect "ios-native: a sed that fails hides no skipped test" 1 "$dir" ios_native_without_sed 98 \
  "$skip_line\t Executed 99 tests, with 1 test skipped and 0 failures (0 unexpected) in 1.0 (1.1) seconds\n"
because "a skipped test checks nothing"

if ((failures > 0)); then
  echo "$failures tool test(s) failed"
  exit 1
fi
echo "all tool tests passed"
