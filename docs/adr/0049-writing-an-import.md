# 49. Writing an import

- Status: accepted (decided under the owner's delegated autonomy, 2026-12-12)
- Date: 2026-12-22

## Context

ADR 0041 decides what an import adds, changes or replaces, as an `ImportPlan` that a preview shows and a write applies. It leaves open how the two stay the same when the journal changes in between, and what an import does with a journal on the device that cannot be read in full: the read it shares with the export (`readJournalSnapshot`, ADR 0040) refuses the whole journal for one bad row, because an export is never partial. ADR 0015 needs the onboarding's setting written with the data, and ADR 0043 needs every import to end before a wipe.

## Decision

`ImportWriter` (`lib/features/backup/data/import_writer.dart`) has two steps: `preview` reads the journal and plans, and `write` applies a preview. It has no user-visible text: `ImportWording` gives it the words that go into notes, in the user's language.

### The user gets what they confirmed

- A preview keeps every row of the eight journal tables as stored, read in the same transaction as the journal it was planned from.
- The write opens one transaction, reads those rows again and compares them. When they are equal, the confirmed plan is the plan of the journal it is about to change (`planImport` is pure), and it is applied. The comparison and the write are in one transaction, so nothing can change in between.
- When any row differs, nothing is written (but for a color that Zadrya chose, which is not compared: docs/adr/0066-substance-colors.md, Import). The result is `ImportJournalChanged` with a new preview, and the screen says that the journal changed and asks again. The rows are compared, not the counts: a replace that deletes another dose than the one there at the preview has the same counts. The rule is stricter than a merge needs, and costs one more confirmation in a rare case.
- The new preview has no confirmed doses (ADR 0041, Planned doses), so it asks about them again. A preview asked for with a dose that is no longer planned is refused (`ImportQuestionOutdated`).
- Settings are not compared: a replace writes the file's whatever the device has (but for hidden substance names, which it reads in its own transaction, below), and a merge does not touch them.
- A preview is written once. A second write finds a changed journal and adds nothing.

### One transaction

- A replace deletes the tables of the plan, children first. Then, in both modes, the records are inserted, each after those it refers to, and then the rows the plan changes are updated: confirmed doses, texts, sort times. Foreign keys stay on.
- Inserts are plain: an id that is already there fails the import, and is never written over. The one exception is a color, which replaces a row left by a deleted custom substance (ADR 0041, Consequences) or one that Zadrya chose (docs/adr/0066-substance-colors.md, Import).
- Reminders are written switched off, whatever the plan says.
- A replace with settings deletes the stored preferences (`SettingKey`) and writes the file's, except the automatic check for dataset updates, which stays the device's (ADR 0041, Replace). Every other row of `setting`, `onboarding.completed` among them, and `dataset_state` stay. A value this app cannot read is left out, so it reads as its default. Substance names hidden before, or by a value nobody can understand, are stored as hidden in the same transaction, unless the file shows them (ADR 0052, When a file replaces the journal).
- A notes addition that the notes hold already is not written again.
- `alongside` runs last in the same transaction. The import of the first launch passes the write of `onboarding.completed` (`markOnboardingDone`), so that both land or neither does, and removes the `onboarding-pending` marker only afterwards (ADR 0015).
- Any failure rolls everything back and is typed. An `ImportWriteException` holds at most counts, or the type of the underlying error: its message could quote the journal.

### A damaged journal

A row that cannot be read as stored, a row whose experience does not exist, or a reference to a custom record that does not exist cannot come from the app itself, only from tampering, a faulty migration or a damaged file (ADR 0040).

- **A merge is refused** (`ImportJournalDamaged`), with the number of such rows of each kind, as the snapshot counts them (`JournalSnapshotException`, ADR 0040); a broken reference to a custom record comes without counts. A plan made without them would be wrong without saying so: it could add a dose the device has in a row nobody can read, or fail on its id. Nothing is lost by refusing, and the journal stays as it is.
- **A replace is allowed**, since it needs nothing of the device but the number of rows. It is the way to restore a good backup into a damaged journal. It also deletes the rows that cannot be read and those whose experience does not exist, and no export can save them first, so the plan counts them apart (`ImportCounts.unreadable`) and the preview must say how many are lost. The readable rows of an experience that cannot be read are not among them, since the snapshot counts only the experience; like the rows of a broken reference, they are in the number of rows the preview says are deleted (`ImportCounts.removed`), which counts every stored row.
- When the database itself fails, both are refused (`ImportFailed`): nothing could be written either.

### Ending an import

`stop` refuses new previews and writes while it runs, makes a write under way roll back at its next batch, and completes when none reads or writes the database any more. A write that is already committing completes first, and so does a read of the journal.

A write that finds a changed journal and the new preview it makes are one piece of work, so no reading or planning starts after `stop` has completed.

The planning cannot be cancelled, and with a large journal on a slow phone it could outlast the wait of a wipe (ADR 0043), which would then report a failure although a preview writes nothing. So `stop` does not wait for it: the preview throws `ImportStopped` at once and its plan is dropped. What is left is an isolate that works on its own copy in memory, reads and writes nothing, and ends by itself; until then that copy of the journal is in the memory of the app, also after a wipe.

`stop` cancels before its first await and can be called again while an earlier call waits, as `StopWork` asks (`lib/core/work/work_in_flight.dart`, ADR 0043). The notifier of the import screen registers it with `WorkInFlight`, and starts nothing while a wipe holds the work back.

### Large files

Rows are built and inserted 500 at a time, so the UI isolate only works in short pieces. The database runs in its own isolate, and so does the planning.

## Consequences

- A merge into a damaged journal is not possible, also when the damage has nothing to do with the file. The user can only replace, and loses what was logged after the backup. Repairing rows is not part of this decision.
- A preview holds the journal in memory twice, as rows and in the plan's file. The screen drops it when it closes.
- Measured with 50,000 ingestions in an encrypted file database on the development machine (`flutter test`, JIT), with the journal read in linear time: a merge is written in about 0.9 s, and a replace of 100,000 ingestions by 50,000 in about 1.7 s. The UI isolate stops for at most about 50 ms in a merge and 115 ms in a replace, while it compares the rows. The preview takes 1 to 1.5 s and stops the UI isolate for up to 0.5 s, while the rows arrive from the database's isolate and become records. A phone is several times slower, so the screen shows progress that does not depend on an animation being smooth.
- Every journal stream reads again once, after the commit.
