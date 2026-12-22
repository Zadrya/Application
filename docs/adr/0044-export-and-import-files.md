# 44. Where export and import files go

- Status: accepted (decided under the owner's delegated autonomy, 2026-12-11)
- Date: 2026-12-12

## Context

UC-11 shares the export through the system share sheet and UC-12 starts the import by picking a file (docs/SPEC.md, "Import and export"; the stack names `file_picker` and `share_plus`). The spec does not say where the export file is written before it is shared, what happens to the copies the plugins make, or whether the app declares its file types to the system. An export may be plain JSON (after a warning), and even an encrypted one should not outlive the share: any copy left in the app's directories is a copy of the journal the user did not ask for.

## Decision

- **Export only through the share sheet.** The app never writes an export to a user-visible location itself (no "save to Downloads", no storage permission). The user picks the destination in the system sheet (Files, another app, AirDrop). The app shares only files, never a URI or text with a link: on iOS the share sheet may fetch a preview for an http address, which would be a network connection.
- **One staging file in the temporary directory.** The export is written to a single file in the app's temporary directory (`getTemporaryDirectory`: Android `cacheDir`, iOS `Library/Caches`), which neither iCloud Backup nor Android backup copies (ADR 0012). It is deleted as soon as the share sheet returns, whatever the result. Every start sweeps the staging directory, and share_plus's own Android copy (`cache/share_plus/`), so a crash or a kill during the share leaves nothing behind for long. (Amended 2026-12-16: the path on iOS was given as `NSTemporaryDirectory`, which is another directory; the sweep covers both.)
  - Each export has a directory of its own, `export-staging/export-<random>/`, so an export that ends late never deletes the file of the next one.
  - The sweep starts with the app, in the background: no screen waits for it and its failures are ignored, because the next start sweeps again. An export waits for a sweep under way, which would delete its file.
  - **The Android copy outlives the share.** On Android the chosen app reads share_plus's copy after the sheet has closed, at a moment the app cannot know, and a sheet reported as dismissed may still have been used. So that copy is deleted at once only when the sheet failed to open; otherwise it stays in the app's private cache until the next export, the next start or a wipe (ADR 0045).
- **Import through `file_picker`, any file type, detection by content.** The picker is opened with `FileType.any`; the format is decided by the magic `ZDRY` or the JSON shape (docs/SPEC.md, "Import flow", step 1), never by the extension. The app therefore declares no UTType, no document type and no Info.plist key, and adds no Android intent filter. The 50 MB limit is checked against `PlatformFile.size` before the bytes are read; the picker has already copied the file into its cache by then, so the limit bounds the read, not that copy.
- **The picker's copy is deleted after reading.** `file_picker` copies the picked document into the app's cache (`flutter_file_picker/` on iOS, `file_picker/` on Android). The import reads it once (50 MB limit) and deletes it, then calls `clearTemporaryFiles`; the start-up sweep covers those directories too.

## Audit of the resolved plugins (2026-12-12)

`share_plus` 13.3.1 and `file_picker` 13.6.1 (federated: `android_file_picker` 2.4.0, `file_picker_darwin` 2.7.0, plus Linux, Windows and web implementations the mobile app never compiles).

- **iOS (Swift Package Manager).** Both packages depend only on `FlutterFramework`. `file_picker_darwin` imports Foundation, UIKit, PhotosUI (`PHPickerViewController`, which needs no photo library permission), UniformTypeIdentifiers and AVFoundation; it no longer pulls DKImagePickerController or SDWebImage. `share_plus` weakly links LinkPresentation and builds the share preview from the local file only (no `LPMetadataProvider` fetch). Both privacy manifests declare no tracking and no collected data. No Info.plist key is needed.
- **Android.** The merged release manifest gains no permission (`make permissions`: 1 entry in release, 2 in debug, 0 in Info.plist, as before). `share_plus` adds a non-exported FileProvider (`cache/share_plus/`) and a non-exported receiver for the chosen target. `android_file_picker` adds `<queries>` entries for `GET_CONTENT`, `OPEN_DOCUMENT`, `OPEN_DOCUMENT_TREE` and `CREATE_DOCUMENT`, which make the system pickers visible to the app and grant no access. Its Gradle dependencies are androidx core, annotation and lifecycle-runtime.
- **Network and telemetry.** The Dart, Kotlin, Swift and Objective-C sources of both plugins were searched (`http`, `URLSession`, `HttpURLConnection`, `Socket`, `analytics`, `telemetry`, Firebase, Sentry): no network call and no telemetry. The only hits are documentation links and `URLConnection.guessContentTypeFromStream`, a local MIME sniffer. `share_plus` uses url_launcher only on Linux, Windows and the web, for mailto links.
- **New transitive packages**, added to `tool/transitive-dependencies.allowed`: `android_file_picker`, `cross_file`, `dbus`, `file_picker_darwin`, `file_picker_linux`, `file_picker_platform_interface`, `file_picker_web`, `petitparser`, `share_plus_platform_interface`, `windows_file_picker`, `xml`. Licenses: BSD-3-Clause (share_plus, cross_file), MIT (the file_picker packages, xml, petitparser), MPL-2.0 (dbus, Linux only); all are on the license allowlist.

## Consequences

- No new permission, Info.plist key or file type registration: the app cannot be opened with a file, and the user always starts an import from Settings.
- A plain JSON export exists on the device only between "Export" and the share sheet closing, apart from what the receiving app keeps, which the warning says, and, on Android, share_plus's copy in the app's private cache until the next export or start. A share sheet that never answers leaves the staging file until the next start or a wipe; on Android a later export also releases it, because share_plus then answers the call still waiting.
- Detection by content means a renamed or extension-less file still imports, and a wrong file is rejected by validation, never by its name.
- If a later plugin version adds a permission, a networking dependency or an Info.plist key, `make permissions`, the dependency check or this audit fails the update, and it is reviewed again.
