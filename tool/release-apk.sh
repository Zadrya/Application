#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Builds the APK that is shared outside the stores, signs it with the key of the
# owner, checks it, and writes it with its SHA-256 to a directory of this version
# in build/release/ (docs/releasing-android.md, docs/adr/0065-android-signed-release.md).
#
# Gradle signs with the debug key, as in every other build, and never learns of
# the key of the owner: this script signs the finished file again with apksigner,
# which replaces that signature. So the password reaches neither a build script
# nor a file in build/. It goes to keytool and apksigner in the environment of
# that one command, never as an argument. The file only gets its name in
# build/release/ once its signature was read back and is not that of the build.
#
# It refuses, before the build: uncommitted changes, a commit that is not in
# origin/main, a version that is not above every tagged one, a schema that
# changed since a tag, a key in the repository, and a key that is not the one of
# tool/release-certificate.sha256.
#
# Usage: tool/release-apk.sh [build|sign]
#   (none)  everything, on the computer of the owner
#   build   up to the finished build, without the key: it stays in build/ with the
#           signature of the debug key
#   sign    signs that build and writes the files. No Gradle and no Flutter run
# The release workflow runs the two parts in two jobs, so that the one with the
# key runs nothing of the build (.github/workflows/release.yml).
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

part="${1:-all}"
case "$part" in
  all | build | sign) ;;
  *)
    echo "usage: $0 [build|sign]" >&2
    exit 2
    ;;
esac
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
  die "there are uncommitted changes: the file must be what a commit gives
$changes"
commit="$(git rev-parse HEAD)" || die "could not ask git for the commit"
read -r name code <<<"$(version_of "$(cat pubspec.yaml)")" || true
[[ -n "${code:-}" ]] || die "pubspec.yaml has no version of the form 1.2.3+4"

# A tag that only the server has would let a used version through.
git fetch --quiet --tags origin || die "could not fetch the tags of the shared versions"
# Its tag must stay reachable, and CI must have seen it.
git merge-base --is-ancestor "$commit" refs/remotes/origin/main ||
  die "the commit $commit is not in origin/main: merge it first, then git switch main && git pull"
# Not read from a pipe: git failing would look like no tag at all.
tags="$(git tag --list 'v[0-9]*')" || die "could not list the tags of the shared versions"
last=0
last_tag=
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

# A file with another certificate cannot update the app: whoever then removes it
# to install the new one loses the journal. So the certificate is in the
# repository before the first file is built, and is never taken again from the
# key at hand.
known=tool/release-certificate.sha256
known_certificate=
if [[ -f "$known" ]]; then
  # As keytool and apksigner write it: with colons and in capitals, or not.
  known_certificate="$(tr -d '[:space:]:' <"$known" | tr '[:upper:]' '[:lower:]')" || die "could not read $known"
  [[ "$known_certificate" =~ ^[0-9a-f]{64}$ ]] || die "$known is not the SHA-256 of a certificate"
elif [[ -n "$last_tag" ]]; then
  die "$known is missing, and $last_tag was shared: only the same key can update it. Commit the file again, never with the value of the key at hand: take it from the tag (git show $last_tag:$known), or from an APK that you sent (apksigner verify --print-certs <apk>, \"certificate SHA-256 digest\")"
fi

# --- The tools --------------------------------------------------------------

# On a Mac /usr/bin/java is there without any Java, so each one is tried.
java_home=
for candidate in "${JAVA_HOME:-}" "/Applications/Android Studio.app/Contents/jbr/Contents/Home" \
  "$HOME/Applications/Android Studio.app/Contents/jbr/Contents/Home"; do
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

if [[ "$part" == build ]]; then
  [[ -n "$known_certificate" ]] || die "$known is missing: only make release-apk on the computer of the owner can say what goes there"
else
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
  work="$(mktemp -d)" || die "could not make a temporary directory"
  trap 'rm -rf "${work:?}"' EXIT
  # Now, not after a build of several minutes.
  KEYSTORE_PASSWORD="$password" keytool -exportcert -keystore "$keystore" -alias "$alias" \
    -storepass:env KEYSTORE_PASSWORD -file "$work/certificate" >/dev/null 2>&1 ||
    die "the keystore does not open with this password, or has no key named $alias"
  owner="$(keytool -printcert -file "$work/certificate" 2>/dev/null)" || die "could not read the certificate of the key"
  [[ "$owner" != *"CN=Android Debug"* ]] ||
    die "this keystore holds a debug key: friends must never get a file signed with it"
  key_certificate="$(shasum -a 256 "$work/certificate" | cut -d ' ' -f 1)" || die "could not hash the certificate of the key"
  [[ -n "$known_certificate" ]] ||
    die "$known is missing. Before the first file, write the certificate of your key to it, commit it through a pull request, and run this again on main:
  echo $key_certificate >$known"
  [[ "$key_certificate" == "$known_certificate" ]] ||
    die "this is not the key of the versions that were shared (certificate $key_certificate, $known has another)"
fi

# --- The build --------------------------------------------------------------

# The website links to these two names in the latest release on GitHub
# (Zadrya/zadrya.github.io), so they are the same for every version.
file=zadrya.apk
out="build/release/$name-$code"
# Files of an earlier run must not pass for those of a run that failed.
rm -f "$out/$file" "$out/$file.sha256"
built=build/app/outputs/flutter-apk/app-release.apk
if [[ "$part" != sign ]]; then
  rm -f build/app/outputs/flutter-apk/app-release.apk
  "$tool_dir/gradle-retry.sh" "${flutter[@]}" build apk --release --target-platform "$platforms"
fi
[[ -s "$built" ]] || die "the build left no $built"
# The tag names this commit.
changes="$(git status --porcelain)" || die "could not ask git for uncommitted changes"
[[ -z "$changes" && "$(git rev-parse HEAD)" == "$commit" ]] ||
  die "the repository changed during the build: the file may not be what the commit gives"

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

if [[ "$part" == build ]]; then
  echo "built $name+$code of $commit, not signed yet: $built"
  exit 0
fi

# --- The signature ----------------------------------------------------------

# certificate_of <apk>: the SHA-256 of the certificate of its only signer
certificate_of() {
  local found
  found="$("$build_tools/apksigner" verify --print-certs "$1" 2>/dev/null)" || return 1
  found="$(sed -nE 's/^.*[Ss]igner.* certificate SHA-256 digest: ([0-9a-f]{64})$/\1/p' <<<"$found" | sort -u)"
  [[ "$found" =~ ^[0-9a-f]{64}$ ]] || return 1
  echo "$found"
}

signed="$work/$file"
KEYSTORE_PASSWORD="$password" "$build_tools/apksigner" sign --ks "$keystore" \
  --ks-key-alias "$alias" --ks-pass env:KEYSTORE_PASSWORD --v4-signing-enabled false \
  --out "$signed" "$built" || die "apksigner could not sign the file"
unset password
debug_certificate="$(certificate_of "$built")" || die "could not read the signature of the build"
certificate="$(certificate_of "$signed")" || die "the signature of the signed file is not valid"
[[ "$certificate" != "$debug_certificate" ]] || die "the file is still signed with the debug key"
[[ "$certificate" == "$known_certificate" ]] ||
  die "the file is not signed with the certificate in $known, but with $certificate"
"$build_tools/zipalign" -c -P 16 4 "$signed" >/dev/null || die "the signed file is not aligned"

# --- The file ---------------------------------------------------------------

(cd "$work" && shasum -a 256 "$file" >"$file.sha256") || die "could not hash the signed file"
hash="$(cut -d ' ' -f 1 "$work/$file.sha256")" || die "could not read the hash of the signed file"
megabytes="$(($(wc -c <"$signed") / 1000000))"
mkdir -p "$out"
mv -f "$signed" "$signed.sha256" "$out/"

cat <<END

file:                $out/$file ($megabytes MB)
SHA-256 of the file: $hash
certificate SHA-256: $certificate
                     the same as in $known
commit:              $commit
END
[[ "$part" == all ]] || exit 0
cat <<END

NOT READY TO SHARE. Still to do, in this order (docs/releasing-android.md):
1. Start it on the emulator, which removes the Zadrya that is there:
   make smoke-test-android APK=$out/$file DEVICE=emulator-5554
2. Try it on your own phone ("Before you share it").
3. Tag the commit it was built from:
   git tag -a v$name $commit -m "Zadrya $name" && git push origin v$name
4. Publish both files. From then on the website offers this version to everybody:
   gh release create v$name $out/$file $out/$file.sha256 --repo Zadrya/Application --verify-tag --latest --title "Zadrya $name" --notes "Installation and updates: https://zadrya.github.io/install/"
END
