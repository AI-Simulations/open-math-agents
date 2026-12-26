# Review: step-wait v6b, yield v5b (batch side), yield v5b (merger side)

26 Dec 2026. Trees: H = 64dca7c2b368 (#375362's head), H1 = H + patch 1, H13 = H + patches 1 and 3,
M = main d54e66b22cf3 (18:05Z), M2 = M + patch 2. All three sha256 match. Local runs, no network, no secrets.
The owner asked for a fast finish, so some checks were not done: section 7 lists them for Julian.

## 1. Verdicts

| Patch | Merge, switch off | Switch on |
|---|---|---|
| 1 step-wait v6b | yes | not yet: B1 (one line). B2 strongly advised |
| 2 yield, batch side | yes, but it has no real "off" (section 2). Its batch tests were not run by us | no switch |
| 3 yield, merger side | yes | shadow: yes, though it will show almost nothing. on: no (B3, B4, B5) |

Land 1 and 3 together with #375362: merger_loop.sh and verdict_one.sh each cost a merger restart.
Draft of the fixes: `fix.patch` beside this file (on H13). Only B1, B3 and the marker part of B4 were run with it (e2e.sh).
The cap of 20, B2 and the lock fix in it were NOT run beyond `bash -n`, and the author's tests were not run on it.

## 2. Switched off

- Patch 1 and 3, whole verdict_one.sh, 8 kinds of PR x 7 off forms (56 cases): exit code, output, gh calls, merges,
  credits and hold flag equal on M, H, H1 and H13.
- Step road, 144 cases (12 forms of the file, reduction missing or landed, 3 verdicts, opened before or after): output,
  calls, exit and files left are equal on M, H, H1 and H13.
- One-file-batch road (live today): H13 gives M's answers with the same calls. With a damaged seen file H fails to
  keep its map; H13 does not (our N1 is closed). H13 writes no seen file on that road.
- Dispatcher, 25 off forms: no hold, no call, no tick, no comment. `on <past epoch>` counts as on (N3 still open).
- Not byte-identical in one place: the kept `map-<at>.json` grows from 1.60 MB (M) or 3.11 MB (H) to 3.87 MB at today's
  size (11,392 batches). Time is the same: refresh 1.2 to 1.4 s, later reads about 0.1 s.
- Patch 2 is NOT behind a switch. `BATCH_MAP_PASSED` defaults to 1 (batch_pr.sh:991-993), and the tag always gets a
  fifth blob "passed" (batch_lib.sh:1930), even with 0. Main's present reader gives the same answer with and without
  that blob (run). "meta" is unchanged.

## 3. Points to fix before switching on

B1 (patch 1, verdict_one.sh:1649). The parent has already landed and GitHub refuses the re-run at the first ask: the row
  is held with no stephold record, its saved row goes, and step_hold_requeue never prints it (e2e.sh case 3). Only the
  3-hour scan can bring it back. Fix: write the prerequisite to `stepwait.unread` before `touch order_hold.flag`.
  With the fix the record is kept and the run is printed when its time is over.

B2 (patch 1, verdict_one.sh:1618, advised). An empty pulls list counts as "not known". That was our own fix, for a list
  that is not filled yet. But a reduction landed by the site has no pull request, ever (3b793ab7b8eb: empty for good; 9
  of the last 100 commits on reductions/ were "[site]"). Such a step waits 6 h without a comment, then gets the same
  rejection. Fix: an empty list for a commit over 1 h old means "none". No extra call. Drafted, not run.

B3 (patch 3, merger_loop.sh:1748 and 1975). A batch checker's row held for an older batch is LOST: saved row gone, done
  marker removed, no run id, so batch_hold_requeue prints nothing after the wait, nor when switched off (e2e.sh case 2).
  34 of 125 worker lines were batch rows in our last sample. Step-wait has the cure (ORDER_RETRY); it was not carried over.
  Fix: set ORDER_RETRY=1 for MODE=batch in the batchhold skip, and test batchhold/$SHA at 1975 too. With the fix: row
  kept, respooled by recover.

B4 (patch 3, merger_loop.sh:1532-1557). batch_hold_requeue lacks two of step_hold_requeue's protections:
  - after three unreadable artifacts the done marker stays; the run is printed again and again and the dispatcher skips
    it every time (e2e.sh case 4). Fix: share the marker-freeing block. With the fix the marker is gone.
  - no cap of 20 a pass: after a hand-over or a switch-off every due row is printed in one pass. By reading, not run.

B5 (patches 2 and 3, owner's decision). From reading: the rule will almost never hold anything. A pass is recorded just
  before the batch lands, and the map comes out every 30 to 60 min. So a passed file is on an open, unchanged head only
  if its landing failed or was deferred. Passes also stay in one job's kept store, which only shard 0 and the site-*
  jobs save. Shadow will log close to zero, and that would not prove the rule safe or useful.

Smaller:
- S-a. verdict_one.sh:1065: the wait for the lists' lock ends early only if a `map-` file exists. With only `smap-` a single
  waited 151 s and went on without an answer (3 s with `map-`). Fails open, but costs a slot. Fix drafted, not run.
- S-b. batch_pr.sh:993: `.passed` is read, appended and moved without a lock. 12 runs at the same instant lost 197 of
  240 lines. That is a forced worst case; I did not confirm that two runs of one job overlap. Fix: flock.
- S-c. Step rows held for a batch are respooled about every 2 min, each taking a slot and a vlog line.
- S-d. Two PRs on one head: the second hold replaces the first one's stephold record (by reading).
- S-e. Turn step-wait off through `drain`: straight to `off`, held rows wait for the 3-hour scan or the census.

## 4. Switched on: the questions asked

- Judged twice: not seen. A marker is freed only when over 30 min old and in neither review-rows/ nor writer-turns/.
- Lost for ever: B3 (yield); B1 past the 3-hour scan (step).
- Wait without end: not seen for a normal hold; both have a time limit. B4's marker case never ends by itself.
- Blocking on purpose: closed for the yield. A placeholder or copy that passed no check holds nothing (yield_on.sh 7),
  nor does the author's own batch (2), a newer batch (3) or a head pushed again (6).
- A batch that never lands: holds until the time limit only; closed or landed, it frees the single at the next map (12b).
- GitHub down: a hold already known stays, with 1 call (11b); an unreadable "passed" blob lets the single go on (10).
- Seen file missing or damaged, or map over 3 h old: the single goes on (11c, 11d, 14, 15).
- Hand-over: old-form or damaged state is never restored and the load succeeds. The batchhold rows are carried over.

## 5. Earlier points

Step-wait: S1 empty list closed (with B2's cost); S2a batch rows closed (e2e 1); S2b done marker closed (e2e 5); S2c hold
forgotten mostly closed (S-d remains, and a dropped batch row leaves its record); S3 floor and cap closed; S4 closed.
The four fixes are as we wrote them; the marker rule and the count of heads only (not .q) are as claimed.

Yield: O1 closed for check-proof rows, NOT for batch rows (B3); O2 and O3 first seen per head closed; O4 new files only
closed (by reading); O5 worse (B5); S1 own map closed; S2 one line per would-hold, but vlog keeps 400 lines, so a 48 h
count needs sampling; N1 closed; N2 partly (author greps, our handover.sh ran it); N3 no expiry still open.

False as claimed: "the merger asks a held row again when its wait ends" and "switching off asks each waiting row
once". Both fail for batch rows (B3). The other claims held where tested. The 300-file cap was read, not run.

## 6. Tests

- test_merger_step_wait.sh: 42 of 42 on H, 113 of 113 on H1 and H13. test_merger_batch_yield.sh: 38 of 38 on H and H1,
  65 of 65 on H13.
- 58 test files finished on H, H1 and H13: same exit code on all three, 55 pass. Three fail on all three alike:
  test_one_file_batch_lanes.sh (data/twins.json is not in my partial trees), test_landed_tip.sh (ran without a loopback;
  its re-run was still queued when I stopped) and test_merger_retry.py (4 errors: `git show HEAD:...`, my trees have no git history). To run again
  on full trees. test_merger_hz1.sh also failed without loopback and passes 22 of 22 with it.
- Not covered by the author's tests: a batch row held by the yield (B3), the refused re-run at the first ask (B1), the
  yield's marker after unreadable artifacts (B4), concurrent writes to `.passed`, the lock wait with only `smap-`.

## 7. Applying, and what was not checked

Applying: 1 on H, 3 on top, 2 on M: clean, no offset. All three on M + #375362 + #376293 (fa632b4a9c3f): clean; the two
merger files equal H13's, the two batch files equal M2's; `bash -n` passes. Main has moved since 18:05Z.

Not checked, for Julian:
1. No batch or open-map test was run on M or M2, test_batch_map_passed.sh included. Patch 2 rests on reading, the apply
   check and the reader comparison above.
2. No test was run on the merged tree (main + both PRs + the three patches).
3. fix.patch: only e2e.sh was run on it. It needs the author's tests, plus new ones for B1 to B4.
4. A stephold round trip through state_save/state_load on H13 (batchhold was run, stephold was not).
5. The tests still queued when I stopped the run; `tests.txt` lists what finished.
6. Nothing ran against a live merger or live GitHub answers.
