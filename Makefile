# SPDX-License-Identifier: GPL-3.0-or-later
#
# Local parity: the CI jobs call these targets. CodeQL, Scorecard and
# dependency review only run in CI. Flutter is pinned in .fvmrc and run through
# fvm; CI installs the same version and sets FLUTTER=flutter DART=dart.

SHELL := bash
.DEFAULT_GOAL := help

BASE ?= origin/main
FLUTTER ?= fvm flutter
DART ?= fvm dart
# Minimum line coverage of lib/**/domain/** (docs/adr/0014-domain-layout-and-purity.md)
# and of lib/**/data/** (docs/SPEC.md), each layer on its own.
DOMAIN_COVERAGE_MIN ?= 95
COVERAGE_MIN ?= 85
# Device for integration tests, empty for the only one connected.
DEVICE ?=
MERGED_MANIFESTS := build/app/intermediates/merged_manifest
# What R8 writes when it shrinks the code and the resources of a release build.
R8_REPORTS := build/app/outputs/mapping/release
# What `make build-android-release` builds for: R8 does the same for each. CI's
# emulator, for the smoke test, is android-x64.
ANDROID_PLATFORM ?= android-arm64
# The file that `make smoke-test-android` tries.
APK ?= build/app/outputs/flutter-apk/app-release.apk
# Golden images are rendered and compared on Linux x64 only, as in CI's test job:
# font rasterization differs on macOS. Elsewhere `make test` skips them and
# `make goldens` runs them in Docker (tool/goldens.sh, CLAUDE.md).
GOLDEN_HOST := $(if $(and $(filter Linux,$(shell uname -s)),$(filter x86_64,$(shell uname -m))),yes,)
# Generated code committed to the repository (CLAUDE.md), checked by `make generated`.
GENERATED := lib/l10n/generated ':(glob)**/*.g.dart'
# Drift schema output committed to the repository (CLAUDE.md), checked by
# `make database-schema`; app_database.g.dart is part of GENERATED above.
DRIFT_DATABASE := lib/core/database/app_database.dart
DRIFT_SCHEMAS := drift_schemas/app_database
DRIFT_STEPS := lib/core/database/app_database.steps.dart
DRIFT_TEST_HELPERS := test/core/database/migrations/app_database/generated
DRIFT_GENERATED := $(DRIFT_STEPS) $(DRIFT_SCHEMAS) $(DRIFT_TEST_HELPERS)
COMMITLINT := npx --yes --package @commitlint/cli@21.2.4 -- commitlint

.PHONY: help setup check check-fast ci lint lint-native format-native pub-get format-check analyze dependencies domain-purity l10n generated database-schema frozen-schemas licenses font-pins icons icons-check goldens goldens-update license-pins test test-scripts test-flutter test-affected coverage \
	integration-test integration-test-android integration-test-ios ios-needed test-ios-native test-android-native permissions orientation backup build-android-debug build-android-release release-apk smoke-test-android build-ios-simulator build-ios-release \
	authorship commitlint commitlint-message commitlint-title

help: ## List the targets
	@grep -E '^[a-z-]+:.*## ' $(MAKEFILE_LIST) | awk -F ':.*## ' '{printf "  %-20s %s\n", $$1, $$2}'

setup: ## Install the git hooks in this clone
	lefthook install

check: lint licenses test ## Lint, licenses and every test (the full Flutter suite)

check-fast: lint licenses test-scripts test-affected license-pins font-pins icons-check ## `check` with only the Flutter tests the uncommitted changes affect: the pre-commit hook
check-fast: LINT_NATIVE_OPTIONS := --changed

ci: check coverage goldens test-android-native permissions orientation backup authorship commitlint ## Everything CI runs on every pull request, except the iOS builds and the tests on a device

lint: format-check analyze dependencies domain-purity l10n generated database-schema frozen-schemas lint-native ## Lint Dart, Kotlin and Swift, the dependency allowlist, the purity of the domain layer, translations, generated code, the Drift schema output, the schemas of shared versions, workflows, YAML, Markdown and shell scripts
	actionlint
	zizmor --no-progress .github/workflows
	yamllint --strict .
	markdownlint-cli2 "**/*.md"
	shellcheck scripts/*.sh tool/*.sh .lefthook/*/*.sh
	scripts/check-no-em-dash.sh

lint-native: ## Lint the Kotlin code with ktlint and, on Linux x64, the Swift code with SwiftLint (tool/lint-native.sh)
	tool/lint-native.sh $(LINT_NATIVE_OPTIONS)

format-native: ## Correct what ktlint and SwiftLint can correct by themselves
	tool/lint-native.sh --fix

format-check: pub-get ## Check that the Dart code is formatted (the language version comes from the resolved packages)
	$(DART) format --output=none --set-exit-if-changed $(wildcard lib test integration_test)

pub-get: ## Fetch the packages exactly as pubspec.lock pins them
	$(FLUTTER) pub get --enforce-lockfile

analyze: pub-get ## Analyze the Dart code with the strict lints
	$(FLUTTER) analyze --fatal-infos --fatal-warnings

dependencies: pub-get ## Check the resolved packages in pubspec.lock against the allowlists in tool/
	tool/check-dependencies.sh

domain-purity: ## Check that lib/**/domain/** imports no Flutter, dart:io or dart:ui, and only allowlisted packages
	tool/check-domain-purity.sh

l10n: ## Check that every message exists in English and Spanish and that lib/ has no user-facing string literal
	python3 -I tool/check-l10n.py

generated: pub-get ## Regenerate the committed generated code and fail if it differs, is untracked or has lost its source
	$(FLUTTER) gen-l10n
	$(DART) run build_runner build
	tool/check-generated-sources.sh
	@git diff --exit-code --stat -- $(GENERATED) || \
		{ echo "error: generated code is stale: run 'make generated' and commit the result" >&2; exit 1; }
	@untracked="$$(git ls-files --others --exclude-standard -- $(GENERATED))"; \
		[[ -z "$$untracked" ]] || { echo "error: generated files not committed: $$untracked" >&2; exit 1; }

database-schema: pub-get ## Regenerate the current Drift schema dump, the migration steps and test helpers; fail if they differ from the working tree
	$(DART) run drift_dev schema dump $(DRIFT_DATABASE) $(DRIFT_SCHEMAS)/
	$(DART) run drift_dev schema steps $(DRIFT_SCHEMAS) $(DRIFT_STEPS)
	$(DART) run drift_dev schema generate $(DRIFT_SCHEMAS) $(DRIFT_TEST_HELPERS)
	@git diff --exit-code --stat -- $(DRIFT_GENERATED) || \
		{ echo "error: Drift output is stale: commit it, and bump schemaVersion instead of changing a released dump" >&2; exit 1; }
	@untracked="$$(git ls-files --others --exclude-standard -- $(DRIFT_GENERATED))"; \
		[[ -z "$$untracked" ]] || { echo "error: Drift output not committed: $$untracked" >&2; exit 1; }

frozen-schemas: ## Check that no schema of the database or of the export changed since a tagged version used it
	tool/check-frozen-schemas.sh

licenses: ## Check that every file has license information (REUSE)
	reuse lint

test: test-scripts test-flutter license-pins font-pins icons-check ## Run the tests

test-scripts: pub-get ## Test the git hooks and the check scripts (needs the pub cache)
	scripts/test-hooks.sh
	scripts/test-hooks-isolation.sh
	DART="$(DART)" tool/test-tools.sh

test-flutter: pub-get ## Run the unit and widget tests, with coverage (and the golden tests on Linux x64)
	$(FLUTTER) test --coverage $(if $(GOLDEN_HOST),,--exclude-tags golden)

test-affected: pub-get ## Run only the unit and widget tests affected by the changes against HEAD (all when unsure, none for docs; tool/affected-tests.py)
	FLUTTER="$(FLUTTER)" tool/test-affected.sh $(if $(GOLDEN_HOST),,--exclude-tags golden)

goldens: ## Run the golden tests on Linux x64 (in Docker elsewhere)
	FLUTTER="$(FLUTTER)" tool/goldens.sh

goldens-update: ## Render the golden images again on Linux x64 (in Docker elsewhere)
	FLUTTER="$(FLUTTER)" tool/goldens.sh --update

license-pins: pub-get ## Check the license exceptions against tool/license-exceptions.lock (needs the pub cache)
	tool/check-license-pins.sh

font-pins: ## Check the bundled Inter files against their pinned SHA-256 (assets/fonts/inter/README.md)
	cd assets/fonts/inter && shasum -a 256 --check --strict SHA256SUMS

icons: ## Render the app icons of iOS and Android from design/app-icon/ (ADR 0059)
	python3 -I tool/render-icons.py

icons-check: ## Check that the app icons are what their sources give
	python3 -I tool/render-icons.py --check

coverage: test-flutter ## Gate the coverage of the domain and data layers
	tool/check-coverage.sh coverage/lcov.info $(DOMAIN_COVERAGE_MIN) $(COVERAGE_MIN)

permissions: build-android-debug build-android-release ## Check the merged manifests of both builds, and the Info.plist and entitlements of every iOS target, against tool/permissions.allowed
	tool/check-permissions.sh \
		$(MERGED_MANIFESTS)/debug/processDebugMainManifest/AndroidManifest.xml \
		$(MERGED_MANIFESTS)/release/processReleaseMainManifest/AndroidManifest.xml \
		ios

orientation: permissions ## Check iPhone-only and portrait-only in the Xcode project, Info.plist and the merged manifests
	tool/check-orientation.sh ios/Runner/Info.plist ios/Runner.xcodeproj/project.pbxproj \
		$(MERGED_MANIFESTS)/debug/processDebugMainManifest/AndroidManifest.xml \
		$(MERGED_MANIFESTS)/release/processReleaseMainManifest/AndroidManifest.xml

backup: permissions ## Check that the merged manifests turn Auto Backup off and exclude every domain from cloud backup and device transfer
	tool/check-backup.sh android/app/src/main/res \
		$(MERGED_MANIFESTS)/debug/processDebugMainManifest/AndroidManifest.xml \
		$(MERGED_MANIFESTS)/release/processReleaseMainManifest/AndroidManifest.xml

integration-test: ## Run the integration tests on a device or emulator (DEVICE=id)
	$(FLUTTER) test integration_test $(if $(DEVICE),-d $(DEVICE))

integration-test-android: ## Run the integration tests on an Android emulator or device (DEVICE=id), retrying once only when the Dart Development Service fails to start (CI)
	FLUTTER="$(FLUTTER)" DEVICE="$(DEVICE)" tool/android-integration-test.sh

integration-test-ios: ## Run the integration tests on an iOS simulator with a watchdog (macOS with Xcode, CI)
	FLUTTER="$(FLUTTER)" tool/ios-integration-test.sh

ios-needed: ## Print ios=true or ios=false: whether the changes from BASE to HEAD need CI's macOS job (tool/ios-needed.sh, ADR 0024)
	@tool/ios-needed.sh $(BASE)

test-ios-native: ## Run the XCTest suite in ios/RunnerTests on an iOS simulator, after build-ios-simulator (macOS with Xcode, CI)
	tool/ios-native-test.sh

test-android-native: build-android-debug ## Run the Kotlin unit tests in android/app/src/test on the JVM
	cd android && ../tool/gradle-retry.sh ./gradlew --quiet :app:testDebugUnitTest --test-dry-run
	cd android && ./gradlew :app:testDebugUnitTest

build-android-debug: ## Build the Android debug APK (retrying only when a Maven repository refuses a download: tool/gradle-retry.sh)
	tool/gradle-retry.sh $(FLUTTER) build apk --debug

build-android-release: ## Build the Android release APK for arm64 (or ANDROID_PLATFORM), signed with the debug key, and check that R8 shrank its code and resources
	rm -rf $(R8_REPORTS)
	tool/gradle-retry.sh $(FLUTTER) build apk --release --target-platform $(ANDROID_PLATFORM)
	@for report in mapping resources; do [[ -s "$(R8_REPORTS)/$$report.txt" ]] || \
		{ echo "error: no $(R8_REPORTS)/$$report.txt: the release build must shrink code and resources" >&2; exit 1; }; done

release-apk: ## Build the APK to share, signed with the key of the owner, in build/release/ (docs/releasing-android.md)
	FLUTTER="$(FLUTTER)" tool/release-apk.sh

smoke-test-android: ## Start a finished APK (APK=path) on an Android emulator (DEVICE=id), from its first launch into the journal; removes the app
	DEVICE="$(DEVICE)" python3 -I tool/android_smoke_test.py "$(APK)"

build-ios-simulator: ## Build the iOS app for the simulator, unsigned (macOS with Xcode)
	$(FLUTTER) build ios --simulator --no-codesign

build-ios-release: ## Build the iOS release app, unsigned (macOS with Xcode)
	$(FLUTTER) build ios --release --no-codesign

authorship: ## Check author, committer and attribution lines of BASE..HEAD
	scripts/check-authorship.sh $(BASE)..HEAD

commitlint: ## Check that the commits in BASE..HEAD are conventional
	$(COMMITLINT) --from $(BASE) --to HEAD --verbose

commitlint-message: ## Check one commit message file (FILE=path), used by the commit-msg hook
	$(COMMITLINT) --edit $(FILE)

commitlint-title: ## Check the pull request title in the PR_TITLE environment variable
	@[[ -n "$$PR_TITLE" ]] || { echo "error: PR_TITLE is empty" >&2; exit 1; }
	@printf '%s\n' "$$PR_TITLE" | $(COMMITLINT) --verbose
