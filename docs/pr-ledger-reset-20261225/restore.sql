-- restore.sql -- NOT RUN. Written by reading only (25 Dec 2026). THE WAY BACK (Julian's condition 3).
-- One transaction that puts every table the reset touches back to what backup.sql copied into pr_ledger_backup_20261225:
-- pr_ingest_pr, pr_ingest_path, pr_ingest_file, pr_ingest_gone (their rows replaced by the copies' rows),
-- pr_ingest_path_040_backup (back to its copied rows: 25,124), the pr_ingest_state row whole (generation included)
-- and the pr_ingest_ledger row whole EXCEPT store_gen and the four pace_* columns (see below).
-- It does NOT use the 040 rollback (that one goes to 039 and to the filing times of 040's first run).
-- It works whether or not a shadow run has written since the reset: whatever was recorded after the backup is
-- discarded. The state it brings back is today's: a first catch-up that cannot finish.
-- BEFORE: .github/pr-ingest off, a green off-mode run, no run queued or in progress (the same rule as the reset).
-- HOW TO RUN: as ONE call of plain "execute SQL" (autocommit; the text has its own BEGIN and COMMIT), as role
-- postgres. NOT "apply migration" (it wraps the text in a transaction of its own and returns no result set).
-- The call shows the LAST statement's result: one row, one JSON value {file, all_pass, failed, lines}.
-- If the transaction fails, the call returns that error and no result set. A FAILURE MID-WAY LEAVES NOTHING.
-- Triggers stay on: 040's store-generation triggers fire and raise pr_ingest_ledger.store_gen ONCE. store_gen is the
-- one value that is not put back: 040's row trigger (lines 360-375) does not let a statement set it, and a store
-- generation that went back could equal one a sender already built on. The pace_* columns (this hour's request
-- counts, not store data) are left as they are. Functions, triggers and grants are the same before and after the
-- reset: nothing to restore there. The publisher's tables are not touched. No sequence, identity or generated
-- column exists on these tables (039, 040; verify.sql V08, V09).
BEGIN;
SET LOCAL lock_timeout = '10s';                     -- a lock not had in 10 s: error, nothing changed
SET LOCAL statement_timeout = '45s';                -- per statement; the API gives up after about a minute
SET LOCAL transaction_timeout = '50s';              -- [?] PostgreSQL 17: the whole transaction; then rollback
SET LOCAL idle_in_transaction_session_timeout = '30s';
SET LOCAL TimeZone = 'UTC';                         -- the checksums read timestamps as text: one zone everywhere
SET LOCAL DateStyle = 'ISO, MDY';

-- the writers' lock order, as 040
LOCK TABLE merger_handoff.pr_ingest_state, merger_handoff.pr_ingest_pr, merger_handoff.pr_ingest_path, merger_handoff.pr_ingest_file IN ACCESS EXCLUSIVE MODE;
LOCK TABLE merger_handoff.pr_ingest_ledger IN ACCESS EXCLUSIVE MODE;
LOCK TABLE merger_handoff.pr_ingest_gone IN ACCESS EXCLUSIVE MODE;
LOCK TABLE merger_handoff.pr_ingest_path_040_backup IN ACCESS EXCLUSIVE MODE;

-- G: the copies are the ones backup.sql made (rows and checksum as its manifest says), no rewind hold is set
DO $guard$
declare
    v_tb record; v_n bigint; v_c text;
begin
    if (select rewind_hold from merger_handoff.pr_ingest_ledger) then
        raise exception 'G1: rewind_hold is set: docs section 8 first';
    end if;
    for v_tb in select * from (values ('pr_ingest_state', 'x.singleton'), ('pr_ingest_ledger', 'x.singleton'), ('pr_ingest_pr', 'x.pr'), ('pr_ingest_path', 'x.pr, x.path COLLATE "C"'), ('pr_ingest_file', 'x.pr, (x.head)::text COLLATE "C", x.path COLLATE "C"'), ('pr_ingest_gone', 'x.pr'), ('pr_ingest_path_040_backup', 'x.pr, x.path COLLATE "C"')) v(t, ord) loop
        execute format($q$select count(*), md5(coalesce(string_agg(x::text, E'\n' order by %s), '')) from %I.%I x$q$,
                       v_tb.ord, 'pr_ledger_backup_20261225', v_tb.t) into v_n, v_c;
        if not exists (select from pr_ledger_backup_20261225.manifest m where m.table_name = v_tb.t and m.row_count = v_n and m.checksum = v_c) then
            raise exception 'G2: the copy of % is not as backup.sql left it (% rows now): nothing restored', v_tb.t, v_n;
        end if;
    end loop;
end $guard$;

-- 1. the four linked tables: children out first, parents in first (the foreign keys are checked; no CASCADE)
DELETE FROM merger_handoff.pr_ingest_gone;
DELETE FROM merger_handoff.pr_ingest_file;
DELETE FROM merger_handoff.pr_ingest_path;
DELETE FROM merger_handoff.pr_ingest_pr;
INSERT INTO merger_handoff.pr_ingest_pr   SELECT * FROM pr_ledger_backup_20261225.pr_ingest_pr;
INSERT INTO merger_handoff.pr_ingest_path SELECT * FROM pr_ledger_backup_20261225.pr_ingest_path;
INSERT INTO merger_handoff.pr_ingest_file SELECT * FROM pr_ledger_backup_20261225.pr_ingest_file;
INSERT INTO merger_handoff.pr_ingest_gone SELECT * FROM pr_ledger_backup_20261225.pr_ingest_gone;

-- 2. 040's own filing backup: back to the copied rows (25,124)
DELETE FROM merger_handoff.pr_ingest_path_040_backup;
INSERT INTO merger_handoff.pr_ingest_path_040_backup SELECT * FROM pr_ledger_backup_20261225.pr_ingest_path_040_backup;

-- 3. the state row, whole (039 lines 30-41: every column but the key)
UPDATE merger_handoff.pr_ingest_state s
   SET generation = b.generation, sweep = b.sweep, complete_sweep = b.complete_sweep, cursor = b.cursor,
       scan_started = b.scan_started, last_created = b.last_created, through_at = b.through_at,
       progress_at = b.progress_at, failures = b.failures
  FROM pr_ledger_backup_20261225.pr_ingest_state b WHERE s.singleton;

-- 4. the ledger row, whole but store_gen and pace_* (040 lines 143-161)
UPDATE merger_handoff.pr_ingest_ledger l
   SET from_sweep = b.from_sweep, applied_at = b.applied_at, caught_up_sweep = b.caught_up_sweep, revision = b.revision,
       verified_main = b.verified_main, sweep_of = b.sweep_of, sweep_listed_at = b.sweep_listed_at,
       caught_up_through = b.caught_up_through, coverage_from = b.coverage_from, main_tip = b.main_tip,
       rewind_hold = b.rewind_hold
  FROM pr_ledger_backup_20261225.pr_ingest_ledger b WHERE l.singleton;

-- CHECK: every table equals its copy again, before the commit; else everything above is undone
DO $check$
declare
    v_tb record; v_n_live bigint; v_n_copy bigint; v_c_live text; v_c_copy text;
begin
    for v_tb in select * from (values ('pr_ingest_state', 'x.singleton'), ('pr_ingest_pr', 'x.pr'), ('pr_ingest_path', 'x.pr, x.path COLLATE "C"'), ('pr_ingest_file', 'x.pr, (x.head)::text COLLATE "C", x.path COLLATE "C"'), ('pr_ingest_gone', 'x.pr'), ('pr_ingest_path_040_backup', 'x.pr, x.path COLLATE "C"')) v(t, ord) loop
        execute format($q$select count(*), md5(coalesce(string_agg(x::text, E'\n' order by %s), '')) from %I.%I x$q$,
                       v_tb.ord, 'merger_handoff', v_tb.t) into v_n_live, v_c_live;
        execute format($q$select count(*), md5(coalesce(string_agg(x::text, E'\n' order by %s), '')) from %I.%I x$q$,
                       v_tb.ord, 'pr_ledger_backup_20261225', v_tb.t) into v_n_copy, v_c_copy;
        if v_n_live <> v_n_copy or v_c_live <> v_c_copy then
            raise exception 'CHECK: % is not equal to its copy after the restore (% rows live, % copied): undone', v_tb.t, v_n_live, v_n_copy;
        end if;
    end loop;
    if (select (to_jsonb(x) - '{store_gen,pace_hour,pace_github,pace_site,pace_page_at}'::text[])::text from merger_handoff.pr_ingest_ledger x)
       is distinct from (select (to_jsonb(x) - '{store_gen,pace_hour,pace_github,pace_site,pace_page_at}'::text[])::text from pr_ledger_backup_20261225.pr_ingest_ledger x) then
        raise exception 'CHECK: the ledger row is not equal to its copy after the restore: undone';
    end if;
    if (select x.store_gen from merger_handoff.pr_ingest_ledger x) <= (select x.store_gen from pr_ledger_backup_20261225.pr_ingest_ledger x) then
        raise exception 'CHECK: store_gen did not go up: undone';
    end if;
end $check$;
COMMIT;

SELECT json_build_object('file', 'restore.sql', 'all_pass', coalesce(bool_and(q.pass), false),
           'failed', coalesce(json_agg(q.item ORDER BY q.item) FILTER (WHERE q.pass IS FALSE), '[]'::json),
           'lines', json_agg(json_build_object('item', q.item, 'expected', q.expected, 'actual', q.actual,
                                               'pass', q.pass) ORDER BY q.item)) AS result
FROM (SELECT r.item, r.expected, r.actual, CASE WHEN r.eq THEN r.expected = r.actual ELSE r.pass END AS pass
      FROM (
    SELECT 'W1 pr_ingest_state: rows and checksum = copy'::text, (SELECT count(*) FROM pr_ledger_backup_20261225.pr_ingest_state)::text, ((SELECT count(*) FROM merger_handoff.pr_ingest_state))::text, ((SELECT count(*) FROM merger_handoff.pr_ingest_state) = (SELECT count(*) FROM pr_ledger_backup_20261225.pr_ingest_state) AND (SELECT md5(coalesce(string_agg(x::text, E'\n' ORDER BY x.singleton), '')) FROM merger_handoff.pr_ingest_state x) = (SELECT md5(coalesce(string_agg(x::text, E'\n' ORDER BY x.singleton), '')) FROM pr_ledger_backup_20261225.pr_ingest_state x))::boolean, false
    UNION ALL SELECT 'W2 pr_ingest_ledger: row = copy (store_gen and the four pace_* columns aside)'::text, 'true'::text, ((SELECT md5(coalesce(string_agg((to_jsonb(x) - '{store_gen,pace_hour,pace_github,pace_site,pace_page_at}'::text[])::text, E'\n' ORDER BY x.singleton), '')) FROM merger_handoff.pr_ingest_ledger x) = (SELECT md5(coalesce(string_agg((to_jsonb(x) - '{store_gen,pace_hour,pace_github,pace_site,pace_page_at}'::text[])::text, E'\n' ORDER BY x.singleton), '')) FROM pr_ledger_backup_20261225.pr_ingest_ledger x))::text, ((SELECT md5(coalesce(string_agg((to_jsonb(x) - '{store_gen,pace_hour,pace_github,pace_site,pace_page_at}'::text[])::text, E'\n' ORDER BY x.singleton), '')) FROM merger_handoff.pr_ingest_ledger x) = (SELECT md5(coalesce(string_agg((to_jsonb(x) - '{store_gen,pace_hour,pace_github,pace_site,pace_page_at}'::text[])::text, E'\n' ORDER BY x.singleton), '')) FROM pr_ledger_backup_20261225.pr_ingest_ledger x))::boolean, false
    UNION ALL SELECT 'W3 pr_ingest_pr: rows and checksum = copy'::text, (SELECT count(*) FROM pr_ledger_backup_20261225.pr_ingest_pr)::text, ((SELECT count(*) FROM merger_handoff.pr_ingest_pr))::text, ((SELECT count(*) FROM merger_handoff.pr_ingest_pr) = (SELECT count(*) FROM pr_ledger_backup_20261225.pr_ingest_pr) AND (SELECT md5(coalesce(string_agg(x::text, E'\n' ORDER BY x.pr), '')) FROM merger_handoff.pr_ingest_pr x) = (SELECT md5(coalesce(string_agg(x::text, E'\n' ORDER BY x.pr), '')) FROM pr_ledger_backup_20261225.pr_ingest_pr x))::boolean, false
    UNION ALL SELECT 'W4 pr_ingest_path: rows and checksum = copy'::text, (SELECT count(*) FROM pr_ledger_backup_20261225.pr_ingest_path)::text, ((SELECT count(*) FROM merger_handoff.pr_ingest_path))::text, ((SELECT count(*) FROM merger_handoff.pr_ingest_path) = (SELECT count(*) FROM pr_ledger_backup_20261225.pr_ingest_path) AND (SELECT md5(coalesce(string_agg(x::text, E'\n' ORDER BY x.pr, x.path COLLATE "C"), '')) FROM merger_handoff.pr_ingest_path x) = (SELECT md5(coalesce(string_agg(x::text, E'\n' ORDER BY x.pr, x.path COLLATE "C"), '')) FROM pr_ledger_backup_20261225.pr_ingest_path x))::boolean, false
    UNION ALL SELECT 'W5 pr_ingest_file: rows and checksum = copy'::text, (SELECT count(*) FROM pr_ledger_backup_20261225.pr_ingest_file)::text, ((SELECT count(*) FROM merger_handoff.pr_ingest_file))::text, ((SELECT count(*) FROM merger_handoff.pr_ingest_file) = (SELECT count(*) FROM pr_ledger_backup_20261225.pr_ingest_file) AND (SELECT md5(coalesce(string_agg(x::text, E'\n' ORDER BY x.pr, (x.head)::text COLLATE "C", x.path COLLATE "C"), '')) FROM merger_handoff.pr_ingest_file x) = (SELECT md5(coalesce(string_agg(x::text, E'\n' ORDER BY x.pr, (x.head)::text COLLATE "C", x.path COLLATE "C"), '')) FROM pr_ledger_backup_20261225.pr_ingest_file x))::boolean, false
    UNION ALL SELECT 'W6 pr_ingest_gone: rows and checksum = copy'::text, (SELECT count(*) FROM pr_ledger_backup_20261225.pr_ingest_gone)::text, ((SELECT count(*) FROM merger_handoff.pr_ingest_gone))::text, ((SELECT count(*) FROM merger_handoff.pr_ingest_gone) = (SELECT count(*) FROM pr_ledger_backup_20261225.pr_ingest_gone) AND (SELECT md5(coalesce(string_agg(x::text, E'\n' ORDER BY x.pr), '')) FROM merger_handoff.pr_ingest_gone x) = (SELECT md5(coalesce(string_agg(x::text, E'\n' ORDER BY x.pr), '')) FROM pr_ledger_backup_20261225.pr_ingest_gone x))::boolean, false
    UNION ALL SELECT 'W7 pr_ingest_path_040_backup: rows and checksum = copy'::text, (SELECT count(*) FROM pr_ledger_backup_20261225.pr_ingest_path_040_backup)::text, ((SELECT count(*) FROM merger_handoff.pr_ingest_path_040_backup))::text, ((SELECT count(*) FROM merger_handoff.pr_ingest_path_040_backup) = (SELECT count(*) FROM pr_ledger_backup_20261225.pr_ingest_path_040_backup) AND (SELECT md5(coalesce(string_agg(x::text, E'\n' ORDER BY x.pr, x.path COLLATE "C"), '')) FROM merger_handoff.pr_ingest_path_040_backup x) = (SELECT md5(coalesce(string_agg(x::text, E'\n' ORDER BY x.pr, x.path COLLATE "C"), '')) FROM pr_ledger_backup_20261225.pr_ingest_path_040_backup x))::boolean, false
    UNION ALL SELECT 'W8 store_gen went up, never back'::text, '> ' || (SELECT store_gen::text FROM pr_ledger_backup_20261225.pr_ingest_ledger)::text, ((SELECT store_gen FROM merger_handoff.pr_ingest_ledger))::text, ((SELECT store_gen FROM merger_handoff.pr_ingest_ledger) > (SELECT store_gen FROM pr_ledger_backup_20261225.pr_ingest_ledger))::boolean, false
    UNION ALL SELECT 'W9 ledger_ok for oma_merger_writer (the PRs query)'::text, 'true'::text, (coalesce((SELECT q.ledger_ok FROM (SELECT r.rolname, bool_and(has_table_privilege(r.oid, 'merger_handoff.' || t.name, p.name))
       AND has_function_privilege(r.oid, 'merger_handoff.pr_ingest_page(jsonb)', 'EXECUTE')
       AND has_function_privilege(r.oid, 'merger_handoff.pr_ingest_begin(bigint)', 'EXECUTE') AS ledger_ok
FROM pg_roles r, (VALUES ('pr_ingest_ledger'), ('pr_ingest_state'), ('pr_ingest_gone'), ('pr_ingest_pr'),
                         ('pr_ingest_path'), ('pr_ingest_file')) t(name),
     (VALUES ('SELECT'), ('UPDATE'), ('INSERT')) p(name)
WHERE r.rolcanlogin AND NOT r.rolsuper AND has_schema_privilege(r.oid, 'merger_handoff', 'USAGE')
  AND NOT (p.name = 'INSERT' AND t.name IN ('pr_ingest_ledger', 'pr_ingest_state'))
GROUP BY r.oid, r.rolname) q WHERE q.rolname = 'oma_merger_writer'), false))::text, (coalesce((SELECT q.ledger_ok FROM (SELECT r.rolname, bool_and(has_table_privilege(r.oid, 'merger_handoff.' || t.name, p.name))
       AND has_function_privilege(r.oid, 'merger_handoff.pr_ingest_page(jsonb)', 'EXECUTE')
       AND has_function_privilege(r.oid, 'merger_handoff.pr_ingest_begin(bigint)', 'EXECUTE') AS ledger_ok
FROM pg_roles r, (VALUES ('pr_ingest_ledger'), ('pr_ingest_state'), ('pr_ingest_gone'), ('pr_ingest_pr'),
                         ('pr_ingest_path'), ('pr_ingest_file')) t(name),
     (VALUES ('SELECT'), ('UPDATE'), ('INSERT')) p(name)
WHERE r.rolcanlogin AND NOT r.rolsuper AND has_schema_privilege(r.oid, 'merger_handoff', 'USAGE')
  AND NOT (p.name = 'INSERT' AND t.name IN ('pr_ingest_ledger', 'pr_ingest_state'))
GROUP BY r.oid, r.rolname) q WHERE q.rolname = 'oma_merger_writer'), false))::boolean, false
) r(item, expected, actual, pass, eq)) q;
-- After it: precheck.sql passes again except C13 (store_gen is higher by design); verify.sql passes.
