# 48. Import detection and reading

- Status: accepted (decided under the owner's delegated autonomy, 2026-12-12)
- Date: 2026-12-15

## Context

The import detects the format of a picked file, decrypts it and validates it before anything else (docs/SPEC.md, Import flow, steps 1 to 4; UC-12). ADR 0040 fixes the refusals of a `.zadrya` file and their order, ADR 0042 those of a PsychonautWiki Journal export and its shape (`{}` is the export of an empty journal), and ADR 0044 that detection uses the content only. They leave open what the user is told for each of those refusals, what a file that is not JSON at all is called, which failures use one of the three password attempts, and what the merge, the write and the preview receive.

## Decision

### Detection

`detectImportFormat` checks the container header, then strict JSON, then the shape: an object with `formatVersion` is a Zadrya document, then `looksLikePwjExport` decides. The header is checked whole, so a truncated, newer or unsupported container is refused before a password is asked for. The size is checked against 50,000,000 bytes (`maxContainerFileLength`) before reading, for every format, and again on the bytes read.

### Refusals

The user is told one of seven things (`ImportRefusalKind`). The name of the check and the path in the document go with it for logs and tests, never content, a file name or a storage error's message.

| Kind | When |
| --- | --- |
| `tooLarge` | Over 50 MB, or over 256 MiB once decompressed. |
| `unreadable` | The storage fails while asking the size or reading. |
| `outOfMemory` | The device ran out of memory (added 2026-12-22; see Running out of memory). |
| `unknownFormat` | Not a container, and not JSON of either shape. |
| `newerZadrya` | `newerContainer`, `newerFormat`, and `parametersOutOfRange` as ADR 0039 asks. Parameters below the bounds, which no Zadrya writes, get the same words. |
| `damaged` | Every other refusal of a file whose format is known. |
| `wrongPassword` | The last password attempt failed. The file may be damaged instead (ADR 0039; see Password attempts). |

### Damaged or unknown

Bytes that are not strict JSON are `damaged` when they start as a JSON object does: an optional byte order mark and white space, `{`, then a key, `}` or the end of the file. Otherwise they are `unknownFormat`. So an export that was cut or edited is called damaged, and a picture or a text file is called unknown. A file with a byte order mark is refused, not repaired: no exporter writes one, so another program changed the file.

### Whole numbers

JSON Schema counts `1.0` and `1e3` as integers, and so does the published export schema, so a file that another tool rewrote that way is valid. The reader follows that verdict: wherever the schema says `integer` (instants, colors, the grouping window, `formatVersion`), a whole decimal is read as the integer, before the records and the settings are built. `formatVersion` is converted before the version check, so `2.0` is a newer Zadrya, not damage. Only exact values convert: beyond ±(2^53 - 1) the file is damaged, as an integer written out there already is (ADR 0040, strict JSON). Real numbers, such as doses, and the free-form `schedule` and `params` of a reminder stay as written.

### Bounds

Validation of a Zadrya document stops at its first 10 violations in document order (`maxSchemaViolations`); the path reported is the first of those by path, so the same file always gives the same refusal. One violation already refuses the file, and a 20 MB list of zeros has ten million. The rules across records (`checkExportRules`) and the PsychonautWiki Journal reader stop at their first refusal. The issues and notes additions of a PsychonautWiki Journal file are kept in full, a few per record at most: they are what the preview shows, and the 50 MB cap bounds them.

The cap bounds the file, not the memory. Near it (49 MB of JSON), reading a PsychonautWiki Journal file of 49 MB of single-dose experiences brought the whole test process to about 1 GB on the development machine, and the review of pull request 97 measured peaks of about 2 GB. A phone may not have that, which is why running out of memory has a refusal of its own (below); real journals are far smaller. No phone has been measured.

### Unexpected failures

The file comes from outside, so any error while detecting, decoding or mapping it that no check foresaw is a `damaged` refusal too. It keeps the error's type, never its message, which may quote the file. After the tag has verified, such a refusal is final like any other, gzip included: otherwise the right password could be tried for ever. A mistake of the app in the context it passes (zone, moment of import) is checked before and throws.

### Running out of memory

(Added 2026-12-22.) A 50 MB file can need several times its size, and a key derivation needs 64 MiB, so a phone can run out of memory over a file with nothing wrong. Calling that file damaged could make the user delete a good backup. So an `OutOfMemoryError` is never a `damaged` refusal: it has a kind of its own, `outOfMemory`, wherever it happens, and the file can be tried again. An encrypted file stays open for its password, no attempt is used, and this holds after the tag has verified too: the exception to "final" above. When the system ends the whole isolate instead, no refusal is made at all, and the flow says that the app failed, not the file (ADR 0050).

### Password attempts

- A file takes three wrong passwords. The third refuses it, and the user picks a file again; picking the same file starts again with three. The limit is the flow the spec describes, not a protection against guessing: whoever holds the file can guess without the app, and Argon2id is what slows that down.
- Only `authenticationFailed` uses an attempt, also for an empty or repeated password. Since the tag cannot tell them apart, a file damaged after its header uses attempts too, and the message after every failed attempt, not only the last, says that the password may be wrong or the file damaged (ADR 0039).
- Any refusal after the tag verifies (a bad gzip member, a newer or invalid document) uses none and is final: the password was right, and asking again cannot help.
- A failure that is not a refusal, such as an isolate that does not start, uses none and the file can be tried again. One attempt runs at a time.
- The attempt state holds a count and never a password. The encrypted bytes are released when the file is read or refused.

### The result

Every format gives one `IncomingJournal`, in the record types of the export document, with `sortAt` computed again from the ingestions for a Zadrya file too (ADR 0040). What a PsychonautWiki Journal file does not have (settings, reminders, export time, versions) is null, not empty, so a replace cannot read it as "reset". Its notes additions and issues (ADR 0042) travel with it, and are empty for a Zadrya file.

## Consequences

- `test/fixtures/backup/detection_cases.json` holds the cases, run on the detection alone and on the whole reader.
- Detection, parsing, validation, mapping and decryption run in another isolate. The `PwjCatalog` given to the reader is sent there, so it must hold plain data only.
- The reader does not delete the picker's copy (ADR 0044): the import flow does, as soon as the bytes are in memory (ADR 0050), since an encrypted file stays there for its password attempts.
- An object with one PsychonautWiki Journal key and otherwise unrelated keys is read as that format (ADR 0042), possibly with no records. The preview's counts and the typed confirmation of a replace are what protect the journal there.
