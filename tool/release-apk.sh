#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Builds the APK that is shared outside the stores, signs it with the key of the
# owner, checks it, and writes it with its SHA-256 to build/release/
# (docs/releasing-android.md, docs/adr/0065-android-signed-release.md).
#
# Gradle signs with the debug key, as in every other build, and never learns of
# the key of the owner: this script signs the finished file again with apksigner,
# which replaces that signature. So the password reaches neither a build script
# nor a file in build/. It goes to keytool and apksigner in the environment of
# that one command, never as an argument. The file only gets its name in
# build/release/ once its signature was read back and is not that of the build.
#
# It refuses, before the build: uncommitted changes, a version that is not above
# every tagged one, a schema that changed since a tag, and a key in the
# repository.
#
# Usage: tool/release-apk.sh
# Environment: ZADRYA_KEYSTORE (the keystore, outside the repository, required),
# ZADRYA_KEY_ALIAS (default zadrya), ZADRYA_KEYSTORE_PASSWORD (asked for when
# unset), FLUTTER (default flutter), ANDROID_HOME, JAVA_HOME,
# GRADLE_RETRY_DELAYS (tool/gradle-retry.sh).
set -euo pipefail

# From here on no command that this script starts finds the password, unless it
# is given to it. A variable that came from outside is still exported after an
# assignment, so one of the same name goes first.
unset password
password="${ZADRYA_KEYSTORE_PASSWORD:-}"
unset ZADRYA_KEYSTORE_PASSWORD

tool_dir="$(cd "$(dirname "$0")" && pwd)"
root="$(git rev-parse --show-toplevel)" || exit 1
cd "$root"
read -ra flutter <<<"${FLUTTER:-flutter}"
app_id=io.github.zadrya.app
platforms=android-arm,android-arm64
abis=(armeabi-v7a arm64-v8a)
# The Dart code, the engine, and SQLite3MultipleCiphers. The key derivation of
# the export is Dart code (docs/adr/0039-export-kdf-and-cipher.md).
libraries=(libapp.so libflutter.so libsqlite3mc.so)

die() {
  echo "error: $*" >&2
  exit 1
}

# --- The version ------------------------------------------------------------

# version_of <pubspec>: "<name> <code>"
version_of() {
  sed -nE 's/^version: *([0-9]+\.[0-9]+\.[0-9]+)\+([1-9][0-9]*) *$/\1 \2/p' <<<"$1"
}

changes="$(git status --porcelain)" || die "could not ask git for uncommitted changes"
[[ -z "$changes" ]] ||
  die "there are uncommitted changes: the file must be what a commit gives"
read -r name code <<<"$(version_of "$(cat pubspec.yaml)")" || true
[[ -n "${code:-}" ]] || die "pubspec.yaml has no version of the form 1.2.3+4"

# A tag that only the server has would let a used version through.
git fetch --quiet --tags origin || die "could not fetch the tags of the shared versions"
# Not read from a pipe: git failing would look like no tag at all.
tags="$(git tag --list 'v[0-9]*')" || die "could not list the tags of the shared versions"
last=0
while IFS= read -r tag; do
  [[ -n "$tag" ]] || continue
  read -r tag_name tag_code <<<"$(version_of "$(git show "refs/tags/$tag:pubspec.yaml")")" || true
  [[ -n "${tag_code:-}" ]] || die "the tag $tag has no version in its pubspec.yaml"
  [[ "$tag_name" != "$name" ]] || die "version $name was shared already ($tag): raise it in pubspec.yaml"
  if ((tag_code > last)); then
    last="$tag_code"
    last_tag="$tag"
  fi
done <<<"$tags"
((code > last)) ||
  die "the version code $code (after the + in pubspec.yaml) is not above $last, that of $last_tag: phones would refuse the update"
((last > 0)) || echo "no tag of a shared version: this is the first one"
"$tool_dir/check-frozen-schemas.sh"

# --- The tools --------------------------------------------------------------

# On a Mac /usr/bin/java is there without any Java, so each one is tried.
java_home=
for candidate in "${JAVA_HOME:-}" "/Applications/Android Studio.app/Contents/jbr/Contents/Home"; do
  if [[ -n "$candidate" && -x "$candidate/bin/keytool" ]]; then
    java_home="$candidate"
    break
  fi
done
if [[ -n "$java_home" ]]; then
  export JAVA_HOME="$java_home" PATH="$java_home/bin:$PATH"
fi
java -version >/dev/null 2>&1 || die "no Java found: install Android Studio or set JAVA_HOME"
sdk="${ANDROID_HOME:-$HOME/Library/Android/sdk}"
build_tools="$(find "$sdk/build-tools" -mindepth 1 -maxdepth 1 -type d 2>/dev/null | sort -V | tail -n 1)" || true
for tool in apksigner zipalign aapt2; do
  [[ -n "$build_tools" && -x "$build_tools/$tool" ]] || die "no $tool in $sdk/build-tools: install the Android SDK Build-Tools or set ANDROID_HOME"
done

# --- The key ----------------------------------------------------------------

keystore="${ZADRYA_KEYSTORE:-}"
alias="${ZADRYA_KEY_ALIAS:-zadrya}"
[[ -n "$keystore" ]] ||
  die "ZADRYA_KEYSTORE is not set: it must be the path of your release keystore (docs/releasing-android.md)"
[[ -f "$keystore" ]] || die "there is no keystore at $keystore"
keystore_dir="$(cd "$(dirname "$keystore")" && pwd -P)" || die "could not open the directory of $keystore"
keystore="$keystore_dir/$(basename "$keystore")"
[[ "$keystore" != "$(pwd -P)"/* ]] || die "the keystore is in the repository: move it out, and never commit it"
if [[ -z "$password" ]]; then
  [[ -t 0 ]] || die "ZADRYA_KEYSTORE_PASSWORD is not set, and there is no terminal to ask for it"
  read -rsp "Password of $keystore: " password || die "no password was given"
  echo
fi
# Now, not after a build of several minutes.
KEYSTORE_PASSWORD="$password" keytool -list -keystore "$keystore" -alias "$alias" \
  -storepass:env KEYSTORE_PASSWORD >/dev/null 2>&1 ||
  die "the keystore does not open with this password, or has no key named $alias"

# --- The build --------------------------------------------------------------

work="$(mktemp -d)"
trap 'rm -rf "${work:?}"' EXIT
built=build/app/outputs/flutter-apk/app-release.apk
rm -f build/app/outputs/flutter-apk/app-release.apk
"$tool_dir/gradle-retry.sh" "${flutter[@]}" build apk --release --target-platform "$platforms"
[[ -s "$built" ]] || die "the build left no $built"

badging="$("$build_tools/aapt2" dump badging "$built")" || die "aapt2 could not read the build"
grep -qF "package: name='$app_id' versionCode='$code' versionName='$name'" <<<"$badging" ||
  die "the build is not version $name+$code of $app_id"
! grep -q '^application-debuggable' <<<"$badging" || die "the build is debuggable"
entries="$(unzip -Z1 "$built")" || die "unzip could not read the build"
# libraries_of <abi>: the names of its native libraries in the build
libraries_of() {
  printf '%s\n' "$entries" | sed -n "s|^lib/$1/||p" | sort
}
# One more would be chosen by a device of that architecture, without the engine.
[[ "$(printf '%s\n' "$entries" | sed -nE 's|^lib/([^/]+)/.*|\1|p' | sort -u)" == "$(printf '%s\n' "${abis[@]}" | sort)" ]] ||
  die "the build has native libraries for other architectures than ${abis[*]}"
for abi in "${abis[@]}"; do
  for library in "${libraries[@]}"; do
    libraries_of "$abi" | grep -xF "$library" >/dev/null || die "the build has no $library for $abi"
  done
  # Others come with the packages: a phone must not be the first to miss one.
  [[ "$(libraries_of "$abi")" == "$(libraries_of "${abis[0]}")" ]] ||
    die "the native libraries for $abi are not those for ${abis[0]}"
done

# --- The signature ----------------------------------------------------------

# certificate_of <apk>: the SHA-256 of the certificate of its only signer
certificate_of() {
  local found
  found="$("$build_tools/apksigner" verify --print-certs "$1" 2>/dev/null)" || return 1
  found="$(sed -nE 's/^.*[Ss]igner.* certificate SHA-256 digest: ([0-9a-f]{64})$/\1/p' <<<"$found" | sort -u)"
  [[ "$found" =~ ^[0-9a-f]{64}$ ]] || return 1
  echo "$found"
}

signed="$work/signed.apk"
KEYSTORE_PASSWORD="$password" "$build_tools/apksigner" sign --ks "$keystore" \
  --ks-key-alias "$alias" --ks-pass env:KEYSTORE_PASSWORD --v4-signing-enabled false \
  --out "$signed" "$built" || die "apksigner could not sign the file"
unset password
debug_certificate="$(certificate_of "$built")" || die "could not read the signature of the build"
certificate="$(certificate_of "$signed")" || die "the signature of the signed file is not valid"
[[ "$certificate" != "$debug_certificate" ]] || die "the file is still signed with the debug key"
! "$build_tools/apksigner" verify --print-certs "$signed" 2>/dev/null | grep 'CN=Android Debug' >/dev/null ||
  die "this keystore holds a debug key: friends must never get a file signed with it"
"$build_tools/zipalign" -c -P 16 4 "$signed" >/dev/null || die "the signed file is not aligned"

# A file with another certificate cannot update the app: whoever then removes it
# to install the new one loses the journal.
known=tool/release-certificate.sha256
if [[ -f "$known" ]]; then
  [[ "$(tr -d '[:space:]' <"$known")" == "$certificate" ]] ||
    die "this is not the key of the versions that were shared (certificate $certificate, $known has another)"
fi

# --- The file ---------------------------------------------------------------

out=build/release
file="zadrya-$name-$code.apk"
mkdir -p "$out"
mv -f "$signed" "$out/$file"
(cd "$out" && shasum -a 256 "$file" >"$file.sha256")

echo
echo "file:                $out/$file ($(($(wc -c <"$out/$file") / 1000000)) MB)"
echo "SHA-256 of the file: $(cut -d ' ' -f 1 "$out/$file.sha256")"
echo "certificate SHA-256: $certificate"
if [[ -f "$known" ]]; then
  echo "                     the same as in $known"
else
  echo "                     write it to $known and commit it"
fi
echo "commit:              $(git rev-parse HEAD)"
