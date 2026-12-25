# Runbook: the PR-ledger store reset through SQL calls only

Nothing here was run. Every SQL file is sent as ONE call of plain "execute SQL" (autocommit, role postgres), never
"apply migration" (it wraps the text in its own transaction and returns no result). Each call shows one row with one
JSON value: `{file, all_pass, failed, lines:[{item, expected, actual, pass}]}`. Lines with `pass: null` are for
information. **Rule everywhere: go on only with `all_pass: true`; on anything else, stop and report the `failed`
list or the error text, change nothing.**

## Before any SQL (from outside)

1. `.github/pr-ingest` on main reads `off`.
2. A pr-ingest run that printed `.github/pr-ingest is off` ended green (exit 7 = the site did not acknowledge: stop).
3. No pr-ingest run is queued or in progress. Cron starts one at :07 and :37; start the SQL between runs
   (:15 to :30, or :45 to :00) and do steps 3 to 7 below in one go (a few minutes).
4. #368352 and #368096 are merged, so the next shadow run uses them.
5. `/api/ledger-status` reads unknown.

## The calls, in order

| # | File | Writes? | Expect | Stop when |
|---|---|---|---|---|
| 1 | `atomicity_probe.sql` | a throwaway schema, undone by its own error | the call **ends with the error** `probe: stopping on purpose` | it returns a result instead of an error, or ends with ANY OTHER error text (`permission denied`, `already exists`, `current transaction is aborted`): that proves nothing, and step 2 would still read `true` |
| 2 | `atomicity_probe_check.sql` | no | `all_pass: true` (the probe's schema is gone) | `false`: this call commits statement by statement. Do not go on. Clean up with `DROP SCHEMA pr_ledger_probe_20261225 CASCADE;` |
| 3 | `backup.sql` | new schema `pr_ledger_backup_20261225`, ten tables; nothing in `merger_handoff` | `all_pass: true`; B1-B7: rows and checksum live = copy, rows 1 / 1 / 51,628 / 120,969 / 120,978 / 51 / 25,124 | an error (nothing was kept; "schema already exists" = a backup is already there: do not drop it without asking), or any line false |
| 4 | `verify.sql` | no | `all_pass: true`; V01-V07 copies equal the tables, V08-V12 are 0 | any line false. `Vj` must show the hour of the green off-mode run: if it is older, this is not the database the workflow writes to |
| 5 | `precheck.sql` | no | `all_pass: true`: owner_ok true, revision 10, rewind_hold false, **rewind_prs 0**, ledger_ok true, released 0. Note `C13` (store_gen, generation = 2145) | any line false |
| 6 | `reset.sql` | **the reset**, one transaction | `all_pass: true`: R01 revision 10, R02 store_gen = before + 1, R03 gone 0, R04-R06 grants unchanged, R10 generation 2146 | an **error** (`PRE n`, `POST n`, `lock timeout`, `statement timeout`): nothing changed; report it. No answer at all, or a dropped connection (`terminating connection due to transaction timeout` is FATAL on PostgreSQL 17): run step 7, it tells which state the store is in |
| 7 | `postcheck.sql` | no | `all_pass: true` (26 lines: 25 checked, 1 for information) | any line false: do not switch to shadow; report; the way back is below |

Then: `.github/pr-ingest` back to `shadow` on main, start a run, watch its log for sweep pages. The site reads known
only after a full sweep, its first catch-up, and the by-number reads of every known PR that is no longer open.
Keep schema `pr_ledger_backup_20261225` until then; drop it only when asked.

If a call answers `current transaction is aborted`, send `ROLLBACK;` once and repeat the call.

## What each file can leave behind when it fails mid-way

- `atomicity_probe.sql`: nothing if the call is all-or-nothing (step 2 proves it); otherwise the schema
  `pr_ledger_probe_20261225` with one table, to drop.
- `backup.sql`, `reset.sql`, `restore.sql`: nothing. Each is one transaction with its own BEGIN and COMMIT and checks
  that raise before the COMMIT. Limits inside: 10 s for a lock, 45 s a statement, 50 s the transaction.
- `verify.sql`, `precheck.sql`, `postcheck.sql`, `atomicity_probe_check.sql`: one SELECT each; they write nothing.

## The way back (written before starting; Julian's condition 3)

Use it if `postcheck.sql` fails after a committed reset, or if the reset turns out wrong later.

1. `.github/pr-ingest` to `off`; wait for a green off-mode run; no run queued or in progress.
2. `restore.sql`, one call. Expect `all_pass: true`: W1-W7 every table equals its copy again (rows and checksum),
   `pr_ingest_path_040_backup` back to 25,124 rows, the state row whole (generation 2145 again), the ledger row whole
   except `store_gen` (higher, by design) and the four `pace_*` columns. An error means nothing was restored.
3. `verify.sql`: expect `all_pass: false` with `failed` exactly
   `["V02b pr_ingest_ledger: checksum, live = copy (the four pace_* columns aside)"]`: store_gen is higher than the
   copy's by design. Every other line must be true. (`precheck.sql` then fails `C13` only: a second reset needs a new backup, so
   the schema would have to be dropped first, only when asked.)
4. Leave pr-ingest off and report. The restored state is today's: a first catch-up that cannot finish.

The 040 rollback file is NOT the way back: it goes to 039 and to the filing times of 040's first run.

## Stop conditions, in one place

- Any `all_pass` that is not `true`, any error text, any call without an answer (then `postcheck.sql`).
- `rewind_prs` not 0, `rewind_hold` true, `released` not 0, `owner_ok` or `ledger_ok` not true.
- A pr-ingest run queued or in progress, or the clock within five minutes after :07 / :37.
- `Vj` (pace_hour) not in the hour of the green off-mode run.
