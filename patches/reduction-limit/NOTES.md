# Issue #132736: stop new losses. Local proposal, nothing sent

Base: main `9c6a1c86748df30f629500aada52143cd9c788b6` (2026-12-26T17:03:20Z). A.patch and B.patch each apply on it alone,
and together in either order.

## A. Prevention

### What is counted
Nothing is counted in the lint. The credit store registers at most 3 reductions of a target (a problem or a step), in the
order the credits arrive, and never lets one go. So "this target has its 3, and they are R1, R4, R7" is true for good once
true. `tools/full_targets.txt` lists such targets with their registered numbers. Any other reduction of one, and any proof
under it at any depth, can never be credited: that is exactly what is refused.

Why not count files on main: a sample of 63 targets with 3 or more files on main (live site, 26 Dec) had 7 (11%) with fewer
than 3 registered: 6 with 2, 1 with 1. A file count refuses a creditable reduction there. Of 22 targets with more than 3
files, 9 had registered numbers other than R1 to R3, so "R4 or above" is wrong too, both ways.

Wrong either way:
- Refuses wrongly: only if the list itself is wrong, or if the limit is raised or a registration deleted later. Then empty
  the list. An old copy never refuses wrongly.
- Lets through: a target that filled since the list was made; two reductions racing for the last place; the lanes below.
  The file is merged as today, and patch B says honestly what became of it.

### THE LIST SHIPS EMPTY: merging A alone refuses nothing in the lint
I may not query the database, and lists derived from the ledger can register other reductions than the store did. To start:
1. `python3 tools/unregistered_reductions.py sql` prints one read-only SELECT. The owner runs it and keeps the CSV.
2. `python3 tools/unregistered_reductions.py full --registered registered.csv --from <time> > new.txt && mv new.txt tools/full_targets.txt`
   (not straight onto the file: the shell would empty it before its header is read). An export that is cut short is refused.
3. Announce `<time>` before it comes. Later copies keep the first one. Refresh daily or so.
About 2,750 targets have 3 or more files on main, so expect at most about 125 KB.
What works at once without the list: `tools/oma.sh reduce` (it asks the site), the desk answer and the join text.

### Pull requests already open
The lint refuses only when it is told that the file was filed at or after the list's `from` time: the pull request's
`created_at` (kept across pushes), or the site's time of receipt. Earlier, or time not known: accepted, with a `warnings`
entry. A file already on main (re-check, shorter proof) is judged as before.
Proposal for an open 4th reduction, or a proof under one: checked and merged as today, told "merged; not credited" (B), and
taken into the separate repair of past work, whose cut-off is the same `from` time. A does not pay them by itself.

### A step proof under an over-limit reduction: refuse, when it is certain
Refused from `from` on, warned before. Nothing could ever pay it, the check costs machine time, and a warning in a log is what
contributors missed so far. The refusal names the registered reductions to work on. Where it is not certain: never refused.

### Told before working
- `oma.sh reduce`: the site's own list of registered reductions (new fields `reductionsRegistered`, `reductionLimit` of
  /api/problems/<id>) refuses at 3 before writing anything. If the site does not say: this clone's list, then 3 files on
  main, which is a guess (wrong in about 1 of 9), so `OMA_REDUCE_ANYWAY=1` passes over that last one.
- `oma.sh next --problem <step>`: refused before any lease when the list says so. `oma.sh check` prints the warnings.
- Desk: a named step the store does not have now gets the reason instead of "No open step right now".
- lib/join.ts: "3 per target, for good", and what to do instead. The refused page has plain words for the two messages.

### Not covered
The site's POST /api/queue still takes such a file (the site lane rejects it before any check); the accept lane of the
checking server is not changed; the publisher and the batch worker know no date, so they only warn.

## B. Honest wording
- Merger comment: posted after the merge and the credit, not before, in the words of what the credit answered. ok: "Merged and
  credited". too_many_reductions (or the lint's `overLimit`, with A): "Merged; not credited: its reduction is beyond the limit
  of 3 for this target". step_not_registered_yet: "credit pending", saying it may never come. No answer: "credit pending".
  Three visible changes: if the job dies between merge and comment, there is no comment; a merge that succeeds on a later
  try is now commented; the GraphQL/REST count is the same, one comment per merge. Merges by git still post none.
- /api/pending: "merged and credited" only when the profile shows that pull request's credit, or the reduction is registered.
  Over the limit: "not credited". Not registered yet: "credit pending". Not known: "merged. Its points, once credited, show on
  the profile". New optional field `credit`. The list of steps is read only if a reduction or step is among the answers.
- /p/<step>, /api/problems/<step>, the brief: a step that is not registered shows no points and one honest line. If the list
  of steps cannot be read, all is as before. No recorded point is read or changed.

## Does merging it make the merger's slots copy their tools again (about 10 to 12 min)?
Per tools/merger_workers.sh:510-516 (REVIEW_TOOLS_EXEMPT); A and B each cost one copy, so one merge of both costs one.

| File | Patch | Copy again |
|---|---|---|
| tools/lint.py, tools/oma.sh, tools/verdict_one.sh, tools/unregistered_reductions.py, tools/full_targets.txt | A | yes |
| tools/batch_lib.sh, tools/batch_pr.sh, tools/site_batch.sh | A | no |
| tools/verdict_one.sh | B | yes |
| .github/workflows/check-proof.yml, .github/workflows/test.yml, lib/, app/, content/i18n/, tests/ | A, B | no |

Each refresh of full_targets.txt also costs a copy unless it is added to REVIEW_TOOLS_EXEMPT. That is safe (an old copy only
misses targets) but not done here: it is the merger's own file. Any change under tools/ also makes rows in flight at the
publisher be judged again, as today.

## Uncertain
- The registered rows come from the shared list of steps. If its fallback is ever made from the ledger, a page could name a
  reduction as over the limit when the store registered it. Display only; the lint does not use it.
- The Hugging Face check path (tools/hf_gate.py) copies a fixed set of files without the list, so its lint answer lacks
  `overLimit` for these files and would not match: they would take the ordinary path. Not tested.
- The real merger was not run: the comment code was run as it stands in the script, with stubs.
- The number of open pull requests concerned was not measured.

## Tests, as run (Linux, git 2.43, node 22)
New: A tests/test_reduction_limit.py, cases in test_unregistered_reductions.py, test_oma.sh, test_site_batch.sh,
desk-step-onmain and refusal tests. B tests/test_credit_words.sh, tests/credit-wording.test.mjs. All pass on their patch, and
the shared ones on A and B together. Without the change they fail, except the new site-lane case, not run without A.
- Existing, A: test_oma, test_oma_batch, test_site_batch, test_batch_pr, test_lint, test_lint_already_proved,
  test_check_proof_workflow, test_lint_main_fallback, test_merger_intake, test_land_audit_lanes, test_verdict_accept_read,
  test_verdict_lint_local (wrapper): pass.
- Existing, B: test_merger_api_merge, test_land_audit(.py, _lanes), test_merger_intake, test_close_if_rejected,
  test_verdict_* (6), test_merger_gm_ticks, test_merger_late_credit, test_credit_retries, test_backlog_pass_credit,
  test_publisher_shadow, test_one_file_batch(.py, _lanes), test_git_merge_intake, test_old_accepts: pass.
- "wrapper": git 2.43 has no --no-lazy-fetch. 7 of these suites fail on unmodified main for that reason; they were run, on
  main and on the patch, with a small git wrapper that sets GIT_NO_LAZY_FETCH=1 instead.
- Node, all files except api.test.mjs: main 2176 pass 24 fail, A 2177/24, B 2181/23, both 2182/23. The failures are
  the same as on main (one of them passed on B). They were not traced one by one: my tree had older data and content than main,
  and no statements/. Types: 3 errors on main, on A, on B and on both.

## To continue: what is missing
1. Not passed or not run: test_batch_round.py (58 of 80 fail here, the same ones on main); test_site_batch_remote.sh (cut
   at 1500 s without a FAIL line, no verdict; its run on main was not made); api.test.mjs (12 fail here, on main too); the full CI. Run
   all four in CI, with a recent git, before merging.
2. Run the new site-lane case (3c in tests/test_site_batch.sh) once without A, to see it fail.
3. Fill tools/full_targets.txt (above): the owner's read-only export, a `from` time, its announcement. Until then the lint
   refuses nothing.
4. Decide what open 4th reductions and proofs under them get (proposal above) and use the same `from` time in the repair.
5. Look at /p/<step> of an unregistered step in a browser: the page was tested through its source and data, not rendered.
6. Watch the first ACCEPTED comments made through the merge API after B.
7. Translations: French, Spanish and Portuguese are written, not proofread; Chinese and Hindi wait (null), like 67 others. If
   an Italian file has landed since, the 5 new sentences are needed there too, or tests/i18n.test.mjs fails.
