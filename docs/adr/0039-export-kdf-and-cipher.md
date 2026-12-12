# 39. Export key derivation and cipher

- Status: accepted (decided under the owner's delegated autonomy, 2026-12-11)
- Date: 2026-12-12

## Context

Export is the only backup (docs/SPEC.md, Import and export), and the `.zadrya` file leaves the device in the user's hands. The spec fixes the primitives: "Export encrypted with Argon2id (m=64 MiB, t=3, p=1) and AES-256-GCM; minimum password of 10 characters with a strength meter", verified by "test vectors and round-trip", and "Screenshots and app switcher not hidden (no lock), except on the export password screen" (Non-functional requirements, Security). It names `cryptography` as the library. It does not settle the Argon2 version and output length, the tag length, where the salt and nonce come from, how the password becomes bytes, what a reader does with the parameters it finds in a file, or how the password screen is protected. The file layout is ADR 0040.

## Decision

### Key derivation

- Argon2id, version 1.3 (`0x13`), with m = 65536 KiB (64 MiB), t = 3 iterations, p = 1 lane, and a 32-byte output: the AES-256 key. Argon2's optional secret (K) and associated data (X) are empty.
- The implementation is `DartArgon2id` of `cryptography` 2.9.0, chosen by name, never `Cryptography.instance`, so no platform path is involved and `cryptography_flutter` stays out, as for Ed25519 in ADR 0011. It runs off the UI isolate. On the development machine it takes about 0.4 s for the export parameters (JIT, in `flutter test`); the time on the reference devices is measured by the export slice.
- Every export writes exactly these parameters. They are stored in the header (ADR 0040) so that a later version can raise them without breaking older files.

### Cipher

- AES-256-GCM with a 12-byte nonce and a 16-byte tag, `DartAesGcm.with256bits()` of `cryptography`, also chosen by name.
- One key encrypts exactly one plaintext: the key is derived with a fresh salt for every export, and the file is sealed once.
- A failed tag check is one refusal, "wrong password or damaged file": GCM cannot tell the two apart, and the app does not try to. The import allows three attempts (UC-12).

### Randomness

A fresh 16-byte salt and a fresh 12-byte nonce come from `Random.secure()` (the operating system's generator) for every export. They are never derived from the content, the time or a counter, and never reused. The test vectors fix them only to be reproducible.

### The password

- The password is its UTF-8 bytes exactly as typed: no Unicode normalization, no trimming, no case folding.
- The 10-character minimum counts Unicode scalar values (Dart runes) of the password as typed. The strength meter is the export screen's.
- **Known limit.** Without normalization, the same visible password can be two byte sequences: "ñ" is one code point (NFC) or "n" plus a combining tilde (NFD), depending on the keyboard. A file exported with one does not open with the other. `test/fixtures/backup/argon2id_vectors.json` and `container_vectors.json` pin this: the NFC and NFD spellings give different keys and different files. Normalizing would need Unicode tables that no dependency of the stack provides, and NFKC would also merge characters a user meant as different; keeping the bytes is predictable and is what other tools do. The export screen should say that the password must be typed the same way to open the file.

### Reading: parameters a reader accepts

The header is read before anything is authenticated, so its parameters come from whoever made the file. Before any derivation, a reader refuses (`parametersOutOfRange`) any file whose parameters are outside:

| Parameter | Lowest | Highest |
| --- | --- | --- |
| m (KiB) | 65536 (64 MiB) | 262144 (256 MiB) |
| t | 3 | 10 |
| p | 1 | 4 |

The upper bounds stop a crafted header from exhausting memory (m is a 32-bit field, up to 4 TiB) or hanging the app (t). At the bounds, derivation takes about 1 s here, both for m = 256 MiB with p = 4 and for t = 10. The lower bounds are the export parameters: the app never reads a file weaker than it writes. A tampered header within the bounds changes the AAD and fails the tag check (ADR 0040).

### Keys and passwords in memory

The password and key are kept only for the call that needs them and are not logged. Dart cannot reliably wipe memory, so they may stay in the heap until it is reused; this is a known limit, the same as for the database key (ADR 0009).

### Protecting the password screen

Screenshots and the app switcher are not hidden anywhere else (docs/SPEC.md, Non-functional requirements: "except on the export password screen"). On the screen where the export password is typed, and only there, the app:

- on Android, sets `FLAG_SECURE` on the activity's window when the screen appears and clears it when the screen leaves, whether it is popped, replaced or disposed: no screenshots, no screen recording, and a blank thumbnail in Recents;
- on iOS, covers the scene's windows with an opaque view when the scene is about to become inactive (`UIScene.willDeactivateNotification`, before the app switcher snapshot) and removes it when the scene is active again (`UIScene.didActivateNotification`), only while that screen is shown. iOS has no API to block a screenshot, so the password field is obscured as everywhere;
- turns off autocorrect, suggestions and personalized keyboard learning on the password fields.

Whether the import's password prompt, which takes the same secret, should be protected too is an open question for the owner: the spec names only the export screen, so it is not protected until the owner decides.

The protection goes on before the first frame of the screen and off only after it is gone, through a platform channel of the export slice; a failure to set it is logged by type and does not block the export, since the field is obscured anyway.

## Consequences

- `test/fixtures/backup/` holds the vectors: RFC 9106 section 5.3 for Argon2id, the 256-bit cases of McGrew and Viega for AES-GCM, and vectors of `tool/backup-vectors.py` (argon2-cffi and pyca/cryptography, independent of the app) at the export parameters and at the reader's upper bounds. `test/features/backup/crypto_vectors_test.dart` checks `DartArgon2id` and `DartAesGcm` against all of them.
- Raising the parameters later needs a new upper bound only if the new values exceed it, and a new app version reads older files as long as they are inside the bounds; older apps refuse files above their bounds with `parametersOutOfRange`, which the export slice should word as "made by a newer Zadrya".
- An import may hold up to 256 MiB for Argon2 and the file and plaintext buffers (ADR 0040) at once; Android 8 devices with little memory may fail at the upper bounds, but never with a file the app wrote.
- The protection of the password screen needs native code on both platforms and a manual review (the spec's verification), plus a widget test that the channel is called on show and on leave. It is built as follows:
  - The channel is `io.github.zadrya.app/secure_screen`, with the methods `enable` and `disable` and no arguments. Dart reaches it only through `SecureScreen` (`lib/core/platform/secure_screen.dart`, `secureScreenProvider`), and screens only through the `SecureScreenScope` widget, which calls `enable` when it is inserted and `disable` when it is removed, never on a rebuild.
  - The port counts its users: the platform hears `enable` from the first and `disable` from the last, so nested scopes keep the protection on until the last one leaves. A failed call still changes the count, so the balancing `disable` is always sent.
  - A failure is a `SecureScreenException` with only its type (`unavailable`, `platformError`) and the method, never the platform's message. A failed `enable` goes to the scope's `onError` (or to `FlutterError.reportError` without one), a failed `disable` to `FlutterError.reportError`; neither blocks the screen. The export screen goes on, without a warning, because the field is obscured anyway and the spec's verification of this requirement is a manual review; it may still tell the user, which is the export slice's choice.
  - Android (`MainActivity.kt`) sets and clears `WindowManager.LayoutParams.FLAG_SECURE` on the UI thread.
  - iOS (`ios/Runner/SecureScreen.swift`) observes `UIScene.willDeactivateNotification` and `UIScene.didActivateNotification` only while enabled, not the `UIApplication` ones: the app is scene based, and the scene's own notifications are the ones that bracket the app switcher snapshot. The cover is a plain opaque view in the system background color over every window of the scene. `disable` removes the observers and any cover. The Swift side is checked only by the `ios` CI job (ADR 0003).
  - No permission and no Info.plist key is needed. The manual review steps are in `docs/manual-checks.md`.
