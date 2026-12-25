-- reset.sql -- NOT RUN. Written by reading only (25 Dec 2026).
-- Julian's condition 2: UPDATE ... SET revision = 3 and the 040 body in ONE call and ONE transaction: any error, and
-- any check below that fails, leaves revision 10 and nothing half-applied.
-- HOW TO RUN: as ONE call of plain "execute SQL" (autocommit; the text has its own BEGIN and COMMIT), as role
-- postgres. NOT "apply migration" (it wraps the text in a transaction of its own and returns no result set).
-- The call shows the LAST statement's result: one row, one JSON value {file, all_pass, failed, lines}.
-- If the transaction fails, the call returns that error (PRE n / POST n / lock timeout / ...) and no result set.
-- A FAILURE MID-WAY LEAVES NOTHING in the store. (If a later call says "current transaction is aborted", send
-- ROLLBACK; once.) If the call returns nothing at all, run postcheck.sql: it tells "reset" from "not reset".
-- ORDER: pr-ingest off -> green off-mode run, none in flight -> atomicity probe -> backup.sql -> verify.sql ->
-- precheck.sql -> THIS -> postcheck.sql -> pr-ingest shadow. Not within five minutes after :07 or :37.
--
-- Built from: (a) the PR's step 4: LOCK TABLE pr_ingest_state, then the UPDATE, both as written there;
-- (b) supabase/pending-review/040_pr_ledger_holds.sql of main, lines 104 to 407, byte for byte; its own "begin;"
-- (103) and "commit;" (408) are left out, because the checks POST 1-9 must come before the one COMMIT;
-- (c) PRE and POST checks, which only read and raise; (d) a last SELECT for the result. No psql syntax anywhere.
-- GRANTs: none needed, none issued (nothing here creates an object); POST 6 proves it or undoes everything.
-- [?] marks a line I am not sure of. None can change data wrongly: the worst is an error, which undoes everything.
BEGIN;
SET LOCAL lock_timeout = '10s';                     -- a lock not had in 10 s: error, nothing changed
SET LOCAL statement_timeout = '45s';                -- per statement; the API gives up after about a minute
SET LOCAL transaction_timeout = '50s';              -- [?] PostgreSQL 17: the whole transaction; then rollback
SET LOCAL idle_in_transaction_session_timeout = '30s';
SET LOCAL TimeZone = 'UTC';                         -- the checksums read timestamps as text: one zone everywhere
SET LOCAL DateStyle = 'ISO, MDY';

-- the PR's step 4, first line: the state row's table first, in the writers' order; then the tables 040 itself locks
-- at its lines 110-119, in its order, so that PRE reads them under the locks
LOCK TABLE merger_handoff.pr_ingest_state IN ACCESS EXCLUSIVE MODE;
LOCK TABLE merger_handoff.pr_ingest_pr, merger_handoff.pr_ingest_path, merger_handoff.pr_ingest_file IN ACCESS EXCLUSIVE MODE;
LOCK TABLE merger_handoff.pr_ingest_ledger IN ACCESS EXCLUSIVE MODE;
LOCK TABLE merger_handoff.pr_ingest_gone IN ACCESS EXCLUSIVE MODE;

-- PRE: the PR's check.sql conditions, and the backup of backup.sql whole and equal to the store, now, under the locks
DO $pre$
declare
    v_tb record; v_n_live bigint; v_n_copy bigint; v_c_live text; v_c_copy text;
begin
    if not coalesce(((SELECT bool_and(pg_has_role(current_user, c.relowner, 'USAGE')) FROM pg_class c
   WHERE c.relnamespace = 'merger_handoff'::regnamespace AND c.relname LIKE 'pr\_ingest\_%' AND c.relkind = 'r')
  AND (SELECT bool_and(pg_has_role(current_user, f.proowner, 'USAGE')) FROM pg_proc f
   WHERE f.pronamespace = 'merger_handoff'::regnamespace AND f.proname LIKE 'pr\_ingest\_%')), false) then
        raise exception 'PRE 1: this login does not own the pr_ingest tables and functions (owner_ok)';
    end if;
    if (select count(*) from merger_handoff.pr_ingest_ledger where singleton and revision = 10 and not rewind_hold) <> 1 then
        raise exception 'PRE 2: the ledger row is not at revision 10 with rewind_hold false';
    end if;
    if (select count(*) from merger_handoff.pr_ingest_pr where pr > 999999999) <> 0 then
        raise exception 'PRE 3: rewind_prs is not 0: hand-made PRs above 999,999,999 exist (docs section 8: delete them first)';
    end if;
    if (select count(*) from merger_handoff.pr_ingest_gone where released_at is not null) <> 0 then
        raise exception 'PRE 4: pr_ingest_gone holds an operator release: write it down first (docs section 8)';
    end if;
    if to_regnamespace('pr_ledger_backup_20261225') is null then
        raise exception 'PRE 5: no backup schema pr_ledger_backup_20261225: run backup.sql and verify.sql first';
    end if;
    for v_tb in select * from (values ('pr_ingest_state', 'x.singleton'), ('pr_ingest_pr', 'x.pr'), ('pr_ingest_path', 'x.pr, x.path COLLATE "C"'), ('pr_ingest_file', 'x.pr, (x.head)::text COLLATE "C", x.path COLLATE "C"'), ('pr_ingest_gone', 'x.pr'), ('pr_ingest_path_040_backup', 'x.pr, x.path COLLATE "C"')) v(t, ord) loop
        execute format($q$select count(*), md5(coalesce(string_agg(x::text, E'\n' order by %s), '')) from %I.%I x$q$,
                       v_tb.ord, 'merger_handoff', v_tb.t) into v_n_live, v_c_live;
        execute format($q$select count(*), md5(coalesce(string_agg(x::text, E'\n' order by %s), '')) from %I.%I x$q$,
                       v_tb.ord, 'pr_ledger_backup_20261225', v_tb.t) into v_n_copy, v_c_copy;
        if v_n_live <> v_n_copy or v_c_live <> v_c_copy then
            raise exception 'PRE 6: % differs from its backup (% rows live, % copied): the store moved, back it up again', v_tb.t, v_n_live, v_n_copy;
        end if;
    end loop;
    if (select (to_jsonb(x) - '{pace_hour,pace_github,pace_site,pace_page_at}'::text[])::text from merger_handoff.pr_ingest_ledger x)
       is distinct from (select (to_jsonb(x) - '{pace_hour,pace_github,pace_site,pace_page_at}'::text[])::text from pr_ledger_backup_20261225.pr_ingest_ledger x) then
        raise exception 'PRE 6: the ledger row differs from its backup: the store moved, back it up again';
    end if;
    if not coalesce((SELECT q.ledger_ok FROM (SELECT r.rolname, bool_and(has_table_privilege(r.oid, 'merger_handoff.' || t.name, p.name))
       AND has_function_privilege(r.oid, 'merger_handoff.pr_ingest_page(jsonb)', 'EXECUTE')
       AND has_function_privilege(r.oid, 'merger_handoff.pr_ingest_begin(bigint)', 'EXECUTE') AS ledger_ok
FROM pg_roles r, (VALUES ('pr_ingest_ledger'), ('pr_ingest_state'), ('pr_ingest_gone'), ('pr_ingest_pr'),
                         ('pr_ingest_path'), ('pr_ingest_file')) t(name),
     (VALUES ('SELECT'), ('UPDATE'), ('INSERT')) p(name)
WHERE r.rolcanlogin AND NOT r.rolsuper AND has_schema_privilege(r.oid, 'merger_handoff', 'USAGE')
  AND NOT (p.name = 'INSERT' AND t.name IN ('pr_ingest_ledger', 'pr_ingest_state'))
GROUP BY r.oid, r.rolname) q WHERE q.rolname = 'oma_merger_writer'), false) then
        raise exception 'PRE 7: ledger_ok is not true for oma_merger_writer before the reset';
    end if;
    if (SELECT count(*) FROM pr_ledger_backup_20261225.acl_before o LEFT JOIN (SELECT 'table'::text AS kind, c.relname::text AS name, array(SELECT e.grantee::regrole::text || ':' || e.privilege_type || CASE WHEN e.is_grantable THEN '*' ELSE '' END FROM aclexplode(coalesce(c.relacl, '{}'::aclitem[])) e WHERE e.grantee <> 0 AND e.grantee <> c.relowner ORDER BY 1)::text AS acl_named,
       c.relacl::text AS acl_raw
FROM pg_class c
WHERE c.relnamespace = 'merger_handoff'::regnamespace AND c.relkind IN ('r', 'v') AND c.relname LIKE 'pr\_ingest\_%'
UNION ALL
SELECT 'function', f.proname::text || '(' || pg_get_function_identity_arguments(f.oid) || ')',
       array(SELECT e.grantee::regrole::text || ':' || e.privilege_type || CASE WHEN e.is_grantable THEN '*' ELSE '' END FROM aclexplode(coalesce(f.proacl, '{}'::aclitem[])) e WHERE e.grantee <> 0 AND e.grantee <> f.proowner ORDER BY 1)::text, f.proacl::text
FROM pg_proc f WHERE f.pronamespace = 'merger_handoff'::regnamespace AND f.proname LIKE 'pr\_ingest\_%'
UNION ALL
SELECT 'schema', ns.nspname::text, array(SELECT e.grantee::regrole::text || ':' || e.privilege_type || CASE WHEN e.is_grantable THEN '*' ELSE '' END FROM aclexplode(coalesce(ns.nspacl, '{}'::aclitem[])) e WHERE e.grantee <> 0 AND e.grantee <> ns.nspowner ORDER BY 1)::text, ns.nspacl::text
FROM pg_namespace ns WHERE ns.nspname = 'merger_handoff') w ON w.kind = o.kind AND w.name = o.name WHERE o.acl_named IS DISTINCT FROM w.acl_named) <> 0 or not NOT EXISTS ((SELECT rolname::text, ledger_ok FROM pr_ledger_backup_20261225.ledger_ok_before EXCEPT SELECT q.rolname::text, q.ledger_ok FROM (SELECT r.rolname, bool_and(has_table_privilege(r.oid, 'merger_handoff.' || t.name, p.name))
       AND has_function_privilege(r.oid, 'merger_handoff.pr_ingest_page(jsonb)', 'EXECUTE')
       AND has_function_privilege(r.oid, 'merger_handoff.pr_ingest_begin(bigint)', 'EXECUTE') AS ledger_ok
FROM pg_roles r, (VALUES ('pr_ingest_ledger'), ('pr_ingest_state'), ('pr_ingest_gone'), ('pr_ingest_pr'),
                         ('pr_ingest_path'), ('pr_ingest_file')) t(name),
     (VALUES ('SELECT'), ('UPDATE'), ('INSERT')) p(name)
WHERE r.rolcanlogin AND NOT r.rolsuper AND has_schema_privilege(r.oid, 'merger_handoff', 'USAGE')
  AND NOT (p.name = 'INSERT' AND t.name IN ('pr_ingest_ledger', 'pr_ingest_state'))
GROUP BY r.oid, r.rolname) q) UNION ALL (SELECT q.rolname::text, q.ledger_ok FROM (SELECT r.rolname, bool_and(has_table_privilege(r.oid, 'merger_handoff.' || t.name, p.name))
       AND has_function_privilege(r.oid, 'merger_handoff.pr_ingest_page(jsonb)', 'EXECUTE')
       AND has_function_privilege(r.oid, 'merger_handoff.pr_ingest_begin(bigint)', 'EXECUTE') AS ledger_ok
FROM pg_roles r, (VALUES ('pr_ingest_ledger'), ('pr_ingest_state'), ('pr_ingest_gone'), ('pr_ingest_pr'),
                         ('pr_ingest_path'), ('pr_ingest_file')) t(name),
     (VALUES ('SELECT'), ('UPDATE'), ('INSERT')) p(name)
WHERE r.rolcanlogin AND NOT r.rolsuper AND has_schema_privilege(r.oid, 'merger_handoff', 'USAGE')
  AND NOT (p.name = 'INSERT' AND t.name IN ('pr_ingest_ledger', 'pr_ingest_state'))
GROUP BY r.oid, r.rolname) q EXCEPT SELECT rolname::text, ledger_ok FROM pr_ledger_backup_20261225.ledger_ok_before)) then
        raise exception 'PRE 7: grants changed since the backup: back up again';
    end if;
end $pre$;

-- the PR's step 4, second line, as written (it matches no row while rewind_hold is set; PRE 2 refused that already)
UPDATE merger_handoff.pr_ingest_ledger SET revision = 3 WHERE singleton AND NOT rewind_hold;

-- ===== 040_pr_ledger_holds.sql (main), lines 104-407, unchanged =====================================================
do $$
begin
    if to_regprocedure('merger_handoff.pr_ingest_page(jsonb)') is null then raise exception '040 needs 039'; end if;
end $$;
-- r9 (P2): every lock first, in the writers' order (pr_ingest_page and tools/pr_ledger.py lock the state row, then
-- write pr / path / file): a writer in flight finishes first, and none can hold a later table while waiting for ours
lock table merger_handoff.pr_ingest_state, merger_handoff.pr_ingest_pr, merger_handoff.pr_ingest_path,
    merger_handoff.pr_ingest_file in access exclusive mode;
do $$
begin
    if to_regclass('merger_handoff.pr_ingest_ledger') is not null then
        lock table merger_handoff.pr_ingest_ledger in access exclusive mode;
    end if;
    if to_regclass('merger_handoff.pr_ingest_gone') is not null then
        lock table merger_handoff.pr_ingest_gone in access exclusive mode;
    end if;
end $$;

create table if not exists merger_handoff.pr_ingest_gone (
    pr integer primary key references merger_handoff.pr_ingest_pr(pr),
    observed_at timestamptz not null,        -- pr_ingest_pr.observed_at when the state was read
    state text not null check (state in ('OPEN', 'CLOSED', 'MERGED', 'UNKNOWN')),   -- r9 writes no UNKNOWN
    merged_at timestamptz,
    merge_oid merger_handoff.oid,
    checked_at timestamptz not null,         -- when the state was read (the ledger's clock)
    released_at timestamptz,                 -- an operator's release only (r9); null: the PR's paths stay held
    retired_at timestamptz,                  -- r10: MERGED and its merge commit is in the site's usable main
    retired_main merger_handoff.oid,         -- r10: that main
    retire_checked_at timestamptz,           -- r10: the last ancestry read for it (the reads rotate)
    check (state <> 'MERGED' or merged_at is not null),
    check (released_at is null or state in ('CLOSED', 'MERGED'))
);
alter table merger_handoff.pr_ingest_gone drop column if exists compared_at;   -- r8's ancestry compares are gone
alter table merger_handoff.pr_ingest_gone add column if not exists retired_at timestamptz;
alter table merger_handoff.pr_ingest_gone add column if not exists retired_main merger_handoff.oid;
alter table merger_handoff.pr_ingest_gone add column if not exists retire_checked_at timestamptz;
alter table merger_handoff.pr_ingest_pr add column if not exists listed_at timestamptz;
alter table merger_handoff.pr_ingest_path add column if not exists absent_at timestamptz;

create table if not exists merger_handoff.pr_ingest_ledger (
    singleton boolean primary key default true check (singleton),
    from_sweep bigint not null,              -- tools/pr_ledger.py builds only on complete_sweep >= from_sweep
    applied_at timestamptz not null
);
alter table merger_handoff.pr_ingest_ledger add column if not exists caught_up_sweep bigint not null default 0;
alter table merger_handoff.pr_ingest_ledger add column if not exists revision integer not null default 2;
alter table merger_handoff.pr_ingest_ledger add column if not exists verified_main merger_handoff.oid;
alter table merger_handoff.pr_ingest_ledger add column if not exists sweep_of bigint;
alter table merger_handoff.pr_ingest_ledger add column if not exists sweep_listed_at timestamptz;
alter table merger_handoff.pr_ingest_ledger add column if not exists caught_up_through timestamptz;   -- r11
alter table merger_handoff.pr_ingest_ledger add column if not exists coverage_from timestamptz;       -- r12
alter table merger_handoff.pr_ingest_ledger add column if not exists store_gen bigint not null default 0;   -- r14
alter table merger_handoff.pr_ingest_ledger add column if not exists pace_hour timestamptz;           -- sweep speed
alter table merger_handoff.pr_ingest_ledger add column if not exists pace_github integer not null default 0;
alter table merger_handoff.pr_ingest_ledger add column if not exists pace_site integer not null default 0;
alter table merger_handoff.pr_ingest_ledger add column if not exists pace_page_at timestamptz;   -- sweep speed r15
alter table merger_handoff.pr_ingest_ledger add column if not exists main_tip merger_handoff.oid;     -- r15
alter table merger_handoff.pr_ingest_ledger add column if not exists rewind_hold boolean not null default false;  -- r16
create table if not exists merger_handoff.pr_ingest_path_040_backup (
    pr integer not null,
    path text not null,
    filing_at timestamptz not null,          -- the filing time before 040 first reset it (restored by the rollback)
    primary key (pr, path)
);
do $$
begin
    if not exists (select from merger_handoff.pr_ingest_ledger where revision >= 10) then
        -- first application of revision 10 (039 alone, r7-r15's 040): nothing recorded before may be built on
        -- (r16: rewind_hold is kept: only the import of docs section 8 clears it)
        insert into merger_handoff.pr_ingest_path_040_backup (pr, path, filing_at)
            select pr, path, filing_at from merger_handoff.pr_ingest_path on conflict do nothing;
        update merger_handoff.pr_ingest_state set cursor = null, scan_started = null, last_created = null,
            through_at = null, generation = generation + 1 where singleton;
        insert into merger_handoff.pr_ingest_ledger (singleton, from_sweep, applied_at, caught_up_sweep, revision)
            select true, s.sweep + 1, clock_timestamp(), 0, 10 from merger_handoff.pr_ingest_state s where s.singleton
            on conflict (singleton) do update set from_sweep = excluded.from_sweep, applied_at = excluded.applied_at,
                caught_up_sweep = 0, revision = 10, verified_main = null, sweep_of = null, sweep_listed_at = null,
                caught_up_through = null, coverage_from = null, main_tip = null,
                store_gen = merger_handoff.pr_ingest_ledger.store_gen + 1;
        update merger_handoff.pr_ingest_path a set filing_at = r.created_at, absent_at = null
            from merger_handoff.pr_ingest_pr r
            where r.pr = a.pr and (a.filing_at is distinct from r.created_at or a.absent_at is not null);
        update merger_handoff.pr_ingest_pr set listed_at = null where listed_at is not null;
        delete from merger_handoff.pr_ingest_gone;
    end if;
    -- r10 (P2): a MERGED row names its merge commit
    if not exists (select from pg_constraint where conname = 'pr_ingest_gone_merge_oid'
                   and conrelid = 'merger_handoff.pr_ingest_gone'::regclass) then
        alter table merger_handoff.pr_ingest_gone add constraint pr_ingest_gone_merge_oid
            check (state <> 'MERGED' or merge_oid is not null);
    end if;
end $$;

create or replace function merger_handoff.pr_ingest_page(page jsonb)
returns text language plpgsql set search_path = merger_handoff, pg_catalog as $$
declare
    s pr_ingest_state;
    p jsonb;
    f jsonb;
    old pr_ingest_pr;
    filed timestamptz;
    seen timestamptz := clock_timestamp();
    created timestamptz;
    last_at timestamptz;
    complete boolean;
    tail timestamptz;
    bound timestamptz;
    l pr_ingest_ledger;
    watermark timestamptz;
    known boolean;
    reopened boolean;
    ledger_page boolean := page ? 'listed_at';
begin
    select * into s from pr_ingest_state where singleton for update;
    select * into l from pr_ingest_ledger where singleton for update;
    -- r11 (P1-A): nothing new is filed at or before the last claim a committed catch-up certified (a tie counts as
    -- later; it only rises). NULL until the first catch-up: never a bound no catch-up certified yet (r10 used
    -- through_at, which the complete sweep raises before its catch-up: the first seed's finds were misdated).
    watermark := l.caught_up_through + interval '1 millisecond';
    if s.scan_started is null or s.generation is distinct from (page->>'generation')::bigint
       or s.cursor is distinct from page->>'cursor' then raise exception 'stale intake page'; end if;
    -- r10 (P1-3): a ledger page's listed_at is min(runner, database) clock, never ahead of this database's clock
    if ledger_page and ((page->>'listed_at')::timestamptz is null or (page->>'listed_at')::timestamptz > seen) then
        raise exception 'invalid intake page listed_at';
    end if;
    -- r13 (P1-1): no ledger page between the first complete sweep and the bootstrap catch-up: the catch-up's floor
    -- and the coverage start must stay that sweep's own bound (a later page raised through_at past PRs it cannot list)
    if ledger_page and s.complete_sweep >= greatest(1, l.from_sweep) and l.caught_up_sweep < greatest(1, l.from_sweep)
    then
        raise exception 'no ledger sweep page before the bootstrap catch-up';
    end if;
    if ledger_page and page->>'cursor' is null then   -- a ledger sweep's first page: its certified start
        update pr_ingest_ledger set sweep_of = s.sweep, sweep_listed_at = (page->>'listed_at')::timestamptz
            where singleton;
        l.sweep_of := s.sweep;
        l.sweep_listed_at := (page->>'listed_at')::timestamptz;
    end if;
    complete := (page->>'complete')::boolean;
    if jsonb_typeof(page->'prs') is distinct from 'array' or jsonb_array_length(page->'prs') > 100
       or complete is null or coalesce(page->>'main', '') !~ '^[0-9a-f]{40}$'
       or not complete and (jsonb_array_length(page->'prs') = 0
           or page->>'next_cursor' is null or page->>'next_cursor' = s.cursor) then
        raise exception 'invalid intake page';
    end if;
    last_at := s.last_created;
    for p in select value from jsonb_array_elements(page->'prs') loop
        created := (p->>'created_at')::timestamptz;
        if created is null or created < last_at or (p->>'pr')::integer is null
           or jsonb_typeof(p->'files') is distinct from 'array' or jsonb_typeof(p->'draft') is distinct from 'boolean'
           or p->>'head' is null and p->>'reason' is null then
            raise exception 'invalid or unordered intake PR';
        end if;
        last_at := created;
        -- 040: a path new to a known PR whose previous file list was complete was pushed after that listing
        -- (less the 120 s listing lag) and after the publishable watermark; a new PR's paths: createdAt, not before
        -- the publishable watermark; otherwise the PR's createdAt
        select * into old from pr_ingest_pr where pr = (p->>'pr')::integer;
        known := found;
        -- r10 (P1-7): a PR an operator released, listed open again (reopened): filed anew, every path. r13 (policy):
        -- any PR recorded closed and listed open again (never its old filings). r14 (P1-1): filed as a new PR,
        -- at greatest(createdAt, floor): the reopen came after the last certified claim (a catch-up that read it
        -- open would have recorded it so), so it holds every receipt after that claim, never one the claim covered
        reopened := known and exists (select from pr_ingest_gone g where g.pr = old.pr
                                      and g.observed_at = old.observed_at
                                      and (g.state = 'CLOSED' or g.released_at is not null));
        if reopened or not known then
            filed := greatest(created, watermark);
        elsif old.reason is not null or old.head is null or old.listed_at is null then
            filed := created;
        else
            filed := greatest(created, old.listed_at - interval '120 seconds', watermark);
        end if;
        insert into pr_ingest_pr(pr, created_at, first_seen, observed_at, head, draft, sweep, reason, listed_at)
            values ((p->>'pr')::integer, created, seen, seen, (p->>'head')::oid, (p->>'draft')::boolean,
                    s.sweep, p->>'reason', (p->>'listed_at')::timestamptz)
            on conflict (pr) do update set observed_at = excluded.observed_at, head = excluded.head,
                draft = excluded.draft, sweep = excluded.sweep, reason = excluded.reason,
                listed_at = excluded.listed_at;
        for f in select value from jsonb_array_elements(p->'files') loop
            if p->>'head' is null or coalesce(f->>'path', '') = ''
               or f->>'reason' is null and (f->>'blob' is null or f->>'mode' is null) then
                raise exception 'invalid intake file';
            end if;
            insert into pr_ingest_path(pr, path, first_seen, filing_at)
                values ((p->>'pr')::integer, f->>'path', seen, filed)
                on conflict (pr, path) do update set filing_at = excluded.filing_at,
                    first_seen = excluded.first_seen, absent_at = null
                where pr_ingest_path.absent_at is not null or reopened;
            insert into pr_ingest_file(pr, head, path, blob, mode, reason, observed_at, main)
                values ((p->>'pr')::integer, (p->>'head')::oid, f->>'path', (f->>'blob')::oid,
                        f->>'mode', f->>'reason', seen, (page->>'main')::oid)
                on conflict (pr, head, path) do update set
                    blob = coalesce(pr_ingest_file.blob, excluded.blob),
                    mode = coalesce(excluded.mode, pr_ingest_file.mode),
                    reason = excluded.reason, observed_at = excluded.observed_at, main = excluded.main;
        end loop;
        -- r9 (P1-7): the ledger's complete list (listed_at, no reason): a path it does not show is absent, and is
        -- filed anew if it comes back
        if p->>'listed_at' is not null and p->>'reason' is null then
            update pr_ingest_path a set absent_at = seen
                where a.pr = (p->>'pr')::integer and a.absent_at is null
                  and a.path not in (select x->>'path' from jsonb_array_elements(p->'files') x);
        end if;
    end loop;
    -- 040: the listing lags writes (and createdAt is whole seconds): 120 s, as the ledger's catch-up (MARGIN).
    tail := date_trunc('second', s.scan_started) - interval '120 seconds';
    -- r10 (P1-3): a ledger sweep's tail is also bounded by its first page's certified listed_at (a fast database
    -- clock cannot claim a time not listed yet); without one (a sweep begun by another writer) no watermark is raised
    if ledger_page then
        if l.sweep_of is distinct from s.sweep or l.sweep_listed_at is null then
            tail := null;
        else
            tail := least(tail, date_trunc('second', l.sweep_listed_at) - interval '120 seconds');
        end if;
    end if;
    if tail is null then
        bound := null;
    elsif complete then
        bound := tail;
    else
        bound := least(last_at - interval '1 microsecond', tail);
    end if;
    -- r14 (P1-2): every page moves the store generation (a sender's delta builds only on its own last write)
    update pr_ingest_ledger set store_gen = store_gen + 1 where singleton;
    update pr_ingest_state set cursor = case when complete then null else page->>'next_cursor' end,
        generation = generation + 1, failures = 0, progress_at = seen,
        scan_started = case when complete then null else s.scan_started end,
        last_created = case when complete then null else last_at end,
        complete_sweep = case when complete then s.sweep else s.complete_sweep end,
        through_at = greatest(s.through_at, bound)
        where singleton;
    return case when complete then 'complete' else 'page' end;
end $$;

-- r14 (review P1-2): any other write to the ledger's tables (an operator's release, a manual fix) moves the store
-- generation too: a sender then seeds instead of a delta that lacks it (statement level, after the write; it locks
-- the ledger row after the written table, so an operator's write may deadlock with a writer in flight: retry it).
-- r15 (review P2): once per transaction. The first write of a transaction bumps; the ledger row's trigger records the
-- bump in a transaction-local marker (oma.store_gen_xact = the transaction's id; a subtransaction rolled back takes
-- the marker and the bump back together), and later writes of the same transaction only compare it. The writes of a
-- transaction become visible in the same commit as its bump, so one bump covers all of them. r15 (review P1-2): on
-- pr_ingest_state too (complete_sweep, through_at and the sweep's cursor change what a put may publish).
create or replace function merger_handoff.pr_ingest_store_gen_bump()
returns trigger language plpgsql set search_path = merger_handoff, pg_catalog as $$
begin
    if to_regclass('merger_handoff.pr_ingest_ledger') is not null   -- never blocks a write without 040's table
       and current_setting('oma.store_gen_xact', true) is distinct from txid_current()::text then
        update pr_ingest_ledger set store_gen = store_gen + 1 where singleton;
    end if;
    return null;
end $$;
-- r15 (review P1-2, P2): the ledger row itself. Any change of a column other than store_gen and the hourly pace
-- reservations (pace_hour, pace_github, pace_site: RESERVE_SQL; pace_page_at: PAGE_SQL; never a store write) is a
-- store write: the transaction's one bump (coverage_from, caught_up_through, caught_up_sweep, verified_main,
-- from_sweep, main_tip, revision, ... set by hand included). An explicit bump (store_gen + 1: RECORD_SQL, BIND_SQL, pr_ingest_page, the
-- statement triggers) is that bump too, once: a second one in the same transaction is kept at the first.
create or replace function merger_handoff.pr_ingest_ledger_gen()
returns trigger language plpgsql set search_path = merger_handoff, pg_catalog as $$
declare
    pace constant text[] := array['store_gen', 'pace_hour', 'pace_github', 'pace_site', 'pace_page_at'];
begin
    if new.store_gen is not distinct from old.store_gen and (to_jsonb(new) - pace) = (to_jsonb(old) - pace) then
        return new;   -- a pace reservation (or no change): not a store write
    end if;
    if current_setting('oma.store_gen_xact', true) is distinct from txid_current()::text then
        new.store_gen := old.store_gen + 1;
        perform set_config('oma.store_gen_xact', txid_current()::text, true);
    else
        new.store_gen := old.store_gen;   -- this transaction has bumped already
    end if;
    return new;
end $$;
drop trigger if exists pr_ingest_store_gen on merger_handoff.pr_ingest_pr;
drop trigger if exists pr_ingest_store_gen on merger_handoff.pr_ingest_path;
drop trigger if exists pr_ingest_store_gen on merger_handoff.pr_ingest_file;
drop trigger if exists pr_ingest_store_gen on merger_handoff.pr_ingest_gone;
drop trigger if exists pr_ingest_store_gen on merger_handoff.pr_ingest_state;
drop trigger if exists pr_ingest_ledger_gen on merger_handoff.pr_ingest_ledger;
create trigger pr_ingest_store_gen after insert or update or delete or truncate on merger_handoff.pr_ingest_pr
    for each statement execute function merger_handoff.pr_ingest_store_gen_bump();
create trigger pr_ingest_store_gen after insert or update or delete or truncate on merger_handoff.pr_ingest_path
    for each statement execute function merger_handoff.pr_ingest_store_gen_bump();
create trigger pr_ingest_store_gen after insert or update or delete or truncate on merger_handoff.pr_ingest_file
    for each statement execute function merger_handoff.pr_ingest_store_gen_bump();
create trigger pr_ingest_store_gen after insert or update or delete or truncate on merger_handoff.pr_ingest_gone
    for each statement execute function merger_handoff.pr_ingest_store_gen_bump();
create trigger pr_ingest_store_gen after insert or update or delete or truncate on merger_handoff.pr_ingest_state
    for each statement execute function merger_handoff.pr_ingest_store_gen_bump();
create trigger pr_ingest_ledger_gen before update on merger_handoff.pr_ingest_ledger
    for each row execute function merger_handoff.pr_ingest_ledger_gen();

do $$
begin
    if to_regclass('merger_handoff.schema_version') is not null then
        insert into merger_handoff.schema_version (migration, revision) values ('040', 10)
            on conflict (migration) do update
            set revision = greatest(merger_handoff.schema_version.revision, excluded.revision);
    end if;
end $$;
revoke all on merger_handoff.pr_ingest_gone, merger_handoff.pr_ingest_ledger,
    merger_handoff.pr_ingest_path_040_backup from public;
revoke execute on function merger_handoff.pr_ingest_page(jsonb) from public;
revoke execute on function merger_handoff.pr_ingest_store_gen_bump() from public;
revoke execute on function merger_handoff.pr_ingest_ledger_gen() from public;
-- ===== end of 040_pr_ledger_holds.sql ================================================================================

-- POST: the docs' step 5, Julian's "revision 10, store_gen +1, gone 0, grants unchanged", and more, BEFORE the commit.
-- Any failure raises: the whole reset is undone.
DO $post$
declare
    v_l merger_handoff.pr_ingest_ledger;
    v_s merger_handoff.pr_ingest_state;
    v_l0 pr_ledger_backup_20261225.pr_ingest_ledger;
    v_s0 pr_ledger_backup_20261225.pr_ingest_state;
    v_n bigint;
begin
    select * into strict v_l from merger_handoff.pr_ingest_ledger;
    select * into strict v_s from merger_handoff.pr_ingest_state;
    select * into strict v_l0 from pr_ledger_backup_20261225.pr_ingest_ledger;
    select * into strict v_s0 from pr_ledger_backup_20261225.pr_ingest_state;
    -- POST 1: the ledger row (step 5: revision 10, from_sweep = sweep + 1, caught_up_sweep 0)
    if v_l.revision <> 10 or v_l.rewind_hold or v_l.caught_up_sweep <> 0 or v_l.from_sweep <> v_s.sweep + 1
       or v_l.caught_up_through is not null or v_l.coverage_from is not null or v_l.verified_main is not null
       or v_l.main_tip is not null or v_l.sweep_of is not null or v_l.sweep_listed_at is not null then
        raise exception 'POST 1: the ledger row is not reset as expected: %', to_jsonb(v_l);
    end if;
    -- POST 2: store_gen is its value at the backup + 1, exactly (040's triggers bump once per transaction; this
    -- transaction's first store write is the UPDATE above); the state's generation likewise (040 line 176)
    if v_l.store_gen <> v_l0.store_gen + 1 or v_s.generation <> v_s0.generation + 1 then
        raise exception 'POST 2: store_gen % -> % and generation % -> %: each must be + 1',
            v_l0.store_gen, v_l.store_gen, v_s0.generation, v_s.generation;
    end if;
    -- POST 3: the state row (step 5: through_at empty); the sweep counters stay
    if v_s.through_at is not null or v_s.cursor is not null or v_s.scan_started is not null
       or v_s.last_created is not null or v_s.sweep <> v_s0.sweep or v_s.complete_sweep <> v_s0.complete_sweep then
        raise exception 'POST 3: the state row is not reset as expected: %', to_jsonb(v_s);
    end if;
    -- POST 4: gone is empty; prs, paths and files are as many as before (step 5)
    if (SELECT count(*) FROM merger_handoff.pr_ingest_gone) <> 0
       or (SELECT count(*) FROM merger_handoff.pr_ingest_pr) <> (SELECT count(*) FROM pr_ledger_backup_20261225.pr_ingest_pr)
       or (SELECT count(*) FROM merger_handoff.pr_ingest_path) <> (SELECT count(*) FROM pr_ledger_backup_20261225.pr_ingest_path)
       or (SELECT count(*) FROM merger_handoff.pr_ingest_file) <> (SELECT count(*) FROM pr_ledger_backup_20261225.pr_ingest_file) then
        raise exception 'POST 4: row counts are not as expected';
    end if;
    -- POST 5: pr_ingest_file untouched; pr rows changed in listed_at only; path rows in filing_at and absent_at only;
    -- 040's own filing backup kept every row it had and now names every path
    if (SELECT md5(coalesce(string_agg(x::text, E'\n' ORDER BY x.pr, (x.head)::text COLLATE "C", x.path COLLATE "C"), '')) FROM merger_handoff.pr_ingest_file x) is distinct from (SELECT md5(coalesce(string_agg(x::text, E'\n' ORDER BY x.pr, (x.head)::text COLLATE "C", x.path COLLATE "C"), '')) FROM pr_ledger_backup_20261225.pr_ingest_file x) then
        raise exception 'POST 5: pr_ingest_file changed';
    end if;
    if (SELECT md5(coalesce(string_agg((to_jsonb(x) - 'listed_at')::text, E'\n' ORDER BY x.pr), '')) FROM merger_handoff.pr_ingest_pr x)
       is distinct from (SELECT md5(coalesce(string_agg((to_jsonb(x) - 'listed_at')::text, E'\n' ORDER BY x.pr), '')) FROM pr_ledger_backup_20261225.pr_ingest_pr x)
       or exists (select from merger_handoff.pr_ingest_pr where listed_at is not null) then
        raise exception 'POST 5: pr_ingest_pr changed beyond listed_at';
    end if;
    if (SELECT md5(coalesce(string_agg((to_jsonb(x) - '{filing_at,absent_at}'::text[])::text, E'\n' ORDER BY x.pr, x.path COLLATE "C"), '')) FROM merger_handoff.pr_ingest_path x)
       is distinct from (SELECT md5(coalesce(string_agg((to_jsonb(x) - '{filing_at,absent_at}'::text[])::text, E'\n' ORDER BY x.pr, x.path COLLATE "C"), '')) FROM pr_ledger_backup_20261225.pr_ingest_path x)
       or exists (select from merger_handoff.pr_ingest_path a join merger_handoff.pr_ingest_pr b on b.pr = a.pr
                  where a.filing_at is distinct from b.created_at or a.absent_at is not null) then
        raise exception 'POST 5: pr_ingest_path changed beyond filing_at and absent_at';
    end if;
    if exists (select from pr_ledger_backup_20261225.pr_ingest_path_040_backup o
               where not exists (select from merger_handoff.pr_ingest_path_040_backup w
                                 where w.pr = o.pr and w.path = o.path and w.filing_at = o.filing_at))
       or exists (select from merger_handoff.pr_ingest_path a
                  where not exists (select from merger_handoff.pr_ingest_path_040_backup w where w.pr = a.pr and w.path = a.path)) then
        raise exception 'POST 5: pr_ingest_path_040_backup is not as expected';
    end if;
    -- POST 6: the grants are unchanged: the PR's ledger_ok is true for the ledger's login and the same as before for
    -- every login, and no named role lost or gained a right on a pr_ingest table or function or on the schema
    if not coalesce((SELECT q.ledger_ok FROM (SELECT r.rolname, bool_and(has_table_privilege(r.oid, 'merger_handoff.' || t.name, p.name))
       AND has_function_privilege(r.oid, 'merger_handoff.pr_ingest_page(jsonb)', 'EXECUTE')
       AND has_function_privilege(r.oid, 'merger_handoff.pr_ingest_begin(bigint)', 'EXECUTE') AS ledger_ok
FROM pg_roles r, (VALUES ('pr_ingest_ledger'), ('pr_ingest_state'), ('pr_ingest_gone'), ('pr_ingest_pr'),
                         ('pr_ingest_path'), ('pr_ingest_file')) t(name),
     (VALUES ('SELECT'), ('UPDATE'), ('INSERT')) p(name)
WHERE r.rolcanlogin AND NOT r.rolsuper AND has_schema_privilege(r.oid, 'merger_handoff', 'USAGE')
  AND NOT (p.name = 'INSERT' AND t.name IN ('pr_ingest_ledger', 'pr_ingest_state'))
GROUP BY r.oid, r.rolname) q WHERE q.rolname = 'oma_merger_writer'), false) then
        raise exception 'POST 6: ledger_ok is not true for oma_merger_writer';
    end if;
    if not NOT EXISTS ((SELECT rolname::text, ledger_ok FROM pr_ledger_backup_20261225.ledger_ok_before EXCEPT SELECT q.rolname::text, q.ledger_ok FROM (SELECT r.rolname, bool_and(has_table_privilege(r.oid, 'merger_handoff.' || t.name, p.name))
       AND has_function_privilege(r.oid, 'merger_handoff.pr_ingest_page(jsonb)', 'EXECUTE')
       AND has_function_privilege(r.oid, 'merger_handoff.pr_ingest_begin(bigint)', 'EXECUTE') AS ledger_ok
FROM pg_roles r, (VALUES ('pr_ingest_ledger'), ('pr_ingest_state'), ('pr_ingest_gone'), ('pr_ingest_pr'),
                         ('pr_ingest_path'), ('pr_ingest_file')) t(name),
     (VALUES ('SELECT'), ('UPDATE'), ('INSERT')) p(name)
WHERE r.rolcanlogin AND NOT r.rolsuper AND has_schema_privilege(r.oid, 'merger_handoff', 'USAGE')
  AND NOT (p.name = 'INSERT' AND t.name IN ('pr_ingest_ledger', 'pr_ingest_state'))
GROUP BY r.oid, r.rolname) q) UNION ALL (SELECT q.rolname::text, q.ledger_ok FROM (SELECT r.rolname, bool_and(has_table_privilege(r.oid, 'merger_handoff.' || t.name, p.name))
       AND has_function_privilege(r.oid, 'merger_handoff.pr_ingest_page(jsonb)', 'EXECUTE')
       AND has_function_privilege(r.oid, 'merger_handoff.pr_ingest_begin(bigint)', 'EXECUTE') AS ledger_ok
FROM pg_roles r, (VALUES ('pr_ingest_ledger'), ('pr_ingest_state'), ('pr_ingest_gone'), ('pr_ingest_pr'),
                         ('pr_ingest_path'), ('pr_ingest_file')) t(name),
     (VALUES ('SELECT'), ('UPDATE'), ('INSERT')) p(name)
WHERE r.rolcanlogin AND NOT r.rolsuper AND has_schema_privilege(r.oid, 'merger_handoff', 'USAGE')
  AND NOT (p.name = 'INSERT' AND t.name IN ('pr_ingest_ledger', 'pr_ingest_state'))
GROUP BY r.oid, r.rolname) q EXCEPT SELECT rolname::text, ledger_ok FROM pr_ledger_backup_20261225.ledger_ok_before)) then
        raise exception 'POST 6: ledger_ok changed for a login';
    end if;
    if (SELECT count(*) FROM pr_ledger_backup_20261225.acl_before o LEFT JOIN (SELECT 'table'::text AS kind, c.relname::text AS name, array(SELECT e.grantee::regrole::text || ':' || e.privilege_type || CASE WHEN e.is_grantable THEN '*' ELSE '' END FROM aclexplode(coalesce(c.relacl, '{}'::aclitem[])) e WHERE e.grantee <> 0 AND e.grantee <> c.relowner ORDER BY 1)::text AS acl_named,
       c.relacl::text AS acl_raw
FROM pg_class c
WHERE c.relnamespace = 'merger_handoff'::regnamespace AND c.relkind IN ('r', 'v') AND c.relname LIKE 'pr\_ingest\_%'
UNION ALL
SELECT 'function', f.proname::text || '(' || pg_get_function_identity_arguments(f.oid) || ')',
       array(SELECT e.grantee::regrole::text || ':' || e.privilege_type || CASE WHEN e.is_grantable THEN '*' ELSE '' END FROM aclexplode(coalesce(f.proacl, '{}'::aclitem[])) e WHERE e.grantee <> 0 AND e.grantee <> f.proowner ORDER BY 1)::text, f.proacl::text
FROM pg_proc f WHERE f.pronamespace = 'merger_handoff'::regnamespace AND f.proname LIKE 'pr\_ingest\_%'
UNION ALL
SELECT 'schema', ns.nspname::text, array(SELECT e.grantee::regrole::text || ':' || e.privilege_type || CASE WHEN e.is_grantable THEN '*' ELSE '' END FROM aclexplode(coalesce(ns.nspacl, '{}'::aclitem[])) e WHERE e.grantee <> 0 AND e.grantee <> ns.nspowner ORDER BY 1)::text, ns.nspacl::text
FROM pg_namespace ns WHERE ns.nspname = 'merger_handoff') w ON w.kind = o.kind AND w.name = o.name WHERE o.acl_named IS DISTINCT FROM w.acl_named) <> 0 then
        raise exception 'POST 6: a grant on a pr_ingest object changed';
    end if;
    -- POST 7: the six triggers are back and enabled
    if (SELECT count(*) FROM pg_trigger g JOIN pg_class c ON c.oid = g.tgrelid
   WHERE NOT g.tgisinternal AND g.tgenabled = 'O' AND c.relnamespace = 'merger_handoff'::regnamespace
     AND (g.tgname = 'pr_ingest_store_gen' AND c.relname IN ('pr_ingest_pr', 'pr_ingest_path', 'pr_ingest_file',
                                                            'pr_ingest_gone', 'pr_ingest_state')
          OR g.tgname = 'pr_ingest_ledger_gen' AND c.relname = 'pr_ingest_ledger')) <> 6 then
        raise exception 'POST 7: the store-generation triggers are not all in place';
    end if;
    -- POST 8: no hand-made PR appeared (rewind_prs)
    if (select count(*) from merger_handoff.pr_ingest_pr where pr > 999999999) <> 0 then
        raise exception 'POST 8: rewind_prs is not 0';
    end if;
    -- POST 9: this transaction wrote no row of any other merger_handoff table (the publisher's), except 040's own line in
    -- schema_version (one row, set to the value it has).  [?] pg_stat_xact_user_tables counts this transaction's own
    -- row changes; with track_counts off it reads 0 and proves nothing.
    select coalesce(sum(w.n_tup_ins + w.n_tup_upd + w.n_tup_del), 0) into v_n from pg_stat_xact_user_tables w
        where w.schemaname = 'merger_handoff' and w.relname not like 'pr\_ingest\_%' and w.relname <> 'schema_version';
    if v_n <> 0 then raise exception 'POST 9: % row changes in tables that are not the ledger''s', v_n; end if;
    select coalesce(sum(w.n_tup_ins + w.n_tup_upd + w.n_tup_del), 0) into v_n from pg_stat_xact_user_tables w
        where w.schemaname = 'merger_handoff' and w.relname = 'schema_version';
    if v_n > 2 then raise exception 'POST 9: % row changes in schema_version', v_n; end if;   -- [?] expected 1
end $post$;

COMMIT;

-- the call's result (after the commit; read only). postcheck.sql is the full list.
SELECT json_build_object('file', 'reset.sql', 'all_pass', coalesce(bool_and(q.pass), false),
           'failed', coalesce(json_agg(q.item ORDER BY q.item) FILTER (WHERE q.pass IS FALSE), '[]'::json),
           'lines', json_agg(json_build_object('item', q.item, 'expected', q.expected, 'actual', q.actual,
                                               'pass', q.pass) ORDER BY q.item)) AS result
FROM (SELECT r.item, r.expected, r.actual, CASE WHEN r.eq THEN r.expected = r.actual ELSE r.pass END AS pass
      FROM (
    SELECT 'R01 revision'::text, 10::text, ((SELECT revision FROM merger_handoff.pr_ingest_ledger))::text, ((SELECT revision = 10 FROM merger_handoff.pr_ingest_ledger))::boolean, false
    UNION ALL SELECT 'R02 store_gen = its value at the backup + 1'::text, (SELECT store_gen + 1 FROM pr_ledger_backup_20261225.pr_ingest_ledger)::text, ((SELECT store_gen FROM merger_handoff.pr_ingest_ledger))::text, ((SELECT store_gen FROM merger_handoff.pr_ingest_ledger) = (SELECT store_gen + 1 FROM pr_ledger_backup_20261225.pr_ingest_ledger))::boolean, false
    UNION ALL SELECT 'R03 gone'::text, 0::text, ((SELECT count(*) FROM merger_handoff.pr_ingest_gone))::text, ((SELECT count(*) FROM merger_handoff.pr_ingest_gone) = 0)::boolean, false
    UNION ALL SELECT 'R04 ledger_ok for oma_merger_writer (the PRs query)'::text, 'true'::text, (coalesce((SELECT q.ledger_ok FROM (SELECT r.rolname, bool_and(has_table_privilege(r.oid, 'merger_handoff.' || t.name, p.name))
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
    UNION ALL SELECT 'R05 ledger_ok of every login as at the backup'::text, 'true'::text, (NOT EXISTS ((SELECT rolname::text, ledger_ok FROM pr_ledger_backup_20261225.ledger_ok_before EXCEPT SELECT q.rolname::text, q.ledger_ok FROM (SELECT r.rolname, bool_and(has_table_privilege(r.oid, 'merger_handoff.' || t.name, p.name))
       AND has_function_privilege(r.oid, 'merger_handoff.pr_ingest_page(jsonb)', 'EXECUTE')
       AND has_function_privilege(r.oid, 'merger_handoff.pr_ingest_begin(bigint)', 'EXECUTE') AS ledger_ok
FROM pg_roles r, (VALUES ('pr_ingest_ledger'), ('pr_ingest_state'), ('pr_ingest_gone'), ('pr_ingest_pr'),
                         ('pr_ingest_path'), ('pr_ingest_file')) t(name),
     (VALUES ('SELECT'), ('UPDATE'), ('INSERT')) p(name)
WHERE r.rolcanlogin AND NOT r.rolsuper AND has_schema_privilege(r.oid, 'merger_handoff', 'USAGE')
  AND NOT (p.name = 'INSERT' AND t.name IN ('pr_ingest_ledger', 'pr_ingest_state'))
GROUP BY r.oid, r.rolname) q) UNION ALL (SELECT q.rolname::text, q.ledger_ok FROM (SELECT r.rolname, bool_and(has_table_privilege(r.oid, 'merger_handoff.' || t.name, p.name))
       AND has_function_privilege(r.oid, 'merger_handoff.pr_ingest_page(jsonb)', 'EXECUTE')
       AND has_function_privilege(r.oid, 'merger_handoff.pr_ingest_begin(bigint)', 'EXECUTE') AS ledger_ok
FROM pg_roles r, (VALUES ('pr_ingest_ledger'), ('pr_ingest_state'), ('pr_ingest_gone'), ('pr_ingest_pr'),
                         ('pr_ingest_path'), ('pr_ingest_file')) t(name),
     (VALUES ('SELECT'), ('UPDATE'), ('INSERT')) p(name)
WHERE r.rolcanlogin AND NOT r.rolsuper AND has_schema_privilege(r.oid, 'merger_handoff', 'USAGE')
  AND NOT (p.name = 'INSERT' AND t.name IN ('pr_ingest_ledger', 'pr_ingest_state'))
GROUP BY r.oid, r.rolname) q EXCEPT SELECT rolname::text, ledger_ok FROM pr_ledger_backup_20261225.ledger_ok_before)))::text, (NOT EXISTS ((SELECT rolname::text, ledger_ok FROM pr_ledger_backup_20261225.ledger_ok_before EXCEPT SELECT q.rolname::text, q.ledger_ok FROM (SELECT r.rolname, bool_and(has_table_privilege(r.oid, 'merger_handoff.' || t.name, p.name))
       AND has_function_privilege(r.oid, 'merger_handoff.pr_ingest_page(jsonb)', 'EXECUTE')
       AND has_function_privilege(r.oid, 'merger_handoff.pr_ingest_begin(bigint)', 'EXECUTE') AS ledger_ok
FROM pg_roles r, (VALUES ('pr_ingest_ledger'), ('pr_ingest_state'), ('pr_ingest_gone'), ('pr_ingest_pr'),
                         ('pr_ingest_path'), ('pr_ingest_file')) t(name),
     (VALUES ('SELECT'), ('UPDATE'), ('INSERT')) p(name)
WHERE r.rolcanlogin AND NOT r.rolsuper AND has_schema_privilege(r.oid, 'merger_handoff', 'USAGE')
  AND NOT (p.name = 'INSERT' AND t.name IN ('pr_ingest_ledger', 'pr_ingest_state'))
GROUP BY r.oid, r.rolname) q) UNION ALL (SELECT q.rolname::text, q.ledger_ok FROM (SELECT r.rolname, bool_and(has_table_privilege(r.oid, 'merger_handoff.' || t.name, p.name))
       AND has_function_privilege(r.oid, 'merger_handoff.pr_ingest_page(jsonb)', 'EXECUTE')
       AND has_function_privilege(r.oid, 'merger_handoff.pr_ingest_begin(bigint)', 'EXECUTE') AS ledger_ok
FROM pg_roles r, (VALUES ('pr_ingest_ledger'), ('pr_ingest_state'), ('pr_ingest_gone'), ('pr_ingest_pr'),
                         ('pr_ingest_path'), ('pr_ingest_file')) t(name),
     (VALUES ('SELECT'), ('UPDATE'), ('INSERT')) p(name)
WHERE r.rolcanlogin AND NOT r.rolsuper AND has_schema_privilege(r.oid, 'merger_handoff', 'USAGE')
  AND NOT (p.name = 'INSERT' AND t.name IN ('pr_ingest_ledger', 'pr_ingest_state'))
GROUP BY r.oid, r.rolname) q EXCEPT SELECT rolname::text, ledger_ok FROM pr_ledger_backup_20261225.ledger_ok_before)))::boolean, false
    UNION ALL SELECT 'R06 grants of named roles changed since the backup'::text, 0::text, ((SELECT count(*) FROM pr_ledger_backup_20261225.acl_before o LEFT JOIN (SELECT 'table'::text AS kind, c.relname::text AS name, array(SELECT e.grantee::regrole::text || ':' || e.privilege_type || CASE WHEN e.is_grantable THEN '*' ELSE '' END FROM aclexplode(coalesce(c.relacl, '{}'::aclitem[])) e WHERE e.grantee <> 0 AND e.grantee <> c.relowner ORDER BY 1)::text AS acl_named,
       c.relacl::text AS acl_raw
FROM pg_class c
WHERE c.relnamespace = 'merger_handoff'::regnamespace AND c.relkind IN ('r', 'v') AND c.relname LIKE 'pr\_ingest\_%'
UNION ALL
SELECT 'function', f.proname::text || '(' || pg_get_function_identity_arguments(f.oid) || ')',
       array(SELECT e.grantee::regrole::text || ':' || e.privilege_type || CASE WHEN e.is_grantable THEN '*' ELSE '' END FROM aclexplode(coalesce(f.proacl, '{}'::aclitem[])) e WHERE e.grantee <> 0 AND e.grantee <> f.proowner ORDER BY 1)::text, f.proacl::text
FROM pg_proc f WHERE f.pronamespace = 'merger_handoff'::regnamespace AND f.proname LIKE 'pr\_ingest\_%'
UNION ALL
SELECT 'schema', ns.nspname::text, array(SELECT e.grantee::regrole::text || ':' || e.privilege_type || CASE WHEN e.is_grantable THEN '*' ELSE '' END FROM aclexplode(coalesce(ns.nspacl, '{}'::aclitem[])) e WHERE e.grantee <> 0 AND e.grantee <> ns.nspowner ORDER BY 1)::text, ns.nspacl::text
FROM pg_namespace ns WHERE ns.nspname = 'merger_handoff') w ON w.kind = o.kind AND w.name = o.name WHERE o.acl_named IS DISTINCT FROM w.acl_named))::text, ((SELECT count(*) FROM pr_ledger_backup_20261225.acl_before o LEFT JOIN (SELECT 'table'::text AS kind, c.relname::text AS name, array(SELECT e.grantee::regrole::text || ':' || e.privilege_type || CASE WHEN e.is_grantable THEN '*' ELSE '' END FROM aclexplode(coalesce(c.relacl, '{}'::aclitem[])) e WHERE e.grantee <> 0 AND e.grantee <> c.relowner ORDER BY 1)::text AS acl_named,
       c.relacl::text AS acl_raw
FROM pg_class c
WHERE c.relnamespace = 'merger_handoff'::regnamespace AND c.relkind IN ('r', 'v') AND c.relname LIKE 'pr\_ingest\_%'
UNION ALL
SELECT 'function', f.proname::text || '(' || pg_get_function_identity_arguments(f.oid) || ')',
       array(SELECT e.grantee::regrole::text || ':' || e.privilege_type || CASE WHEN e.is_grantable THEN '*' ELSE '' END FROM aclexplode(coalesce(f.proacl, '{}'::aclitem[])) e WHERE e.grantee <> 0 AND e.grantee <> f.proowner ORDER BY 1)::text, f.proacl::text
FROM pg_proc f WHERE f.pronamespace = 'merger_handoff'::regnamespace AND f.proname LIKE 'pr\_ingest\_%'
UNION ALL
SELECT 'schema', ns.nspname::text, array(SELECT e.grantee::regrole::text || ':' || e.privilege_type || CASE WHEN e.is_grantable THEN '*' ELSE '' END FROM aclexplode(coalesce(ns.nspacl, '{}'::aclitem[])) e WHERE e.grantee <> 0 AND e.grantee <> ns.nspowner ORDER BY 1)::text, ns.nspacl::text
FROM pg_namespace ns WHERE ns.nspname = 'merger_handoff') w ON w.kind = o.kind AND w.name = o.name WHERE o.acl_named IS DISTINCT FROM w.acl_named) = 0)::boolean, false
    UNION ALL SELECT 'R07 from_sweep = sweep + 1'::text, (SELECT sweep + 1 FROM merger_handoff.pr_ingest_state)::text, ((SELECT from_sweep FROM merger_handoff.pr_ingest_ledger))::text, ((SELECT from_sweep FROM merger_handoff.pr_ingest_ledger) = (SELECT sweep + 1 FROM merger_handoff.pr_ingest_state))::boolean, false
    UNION ALL SELECT 'R08 caught_up_sweep'::text, 0::text, ((SELECT caught_up_sweep FROM merger_handoff.pr_ingest_ledger))::text, ((SELECT caught_up_sweep = 0 FROM merger_handoff.pr_ingest_ledger))::boolean, false
    UNION ALL SELECT 'R09 through_at'::text, 'empty'::text, ((SELECT coalesce(through_at::text, 'empty') FROM merger_handoff.pr_ingest_state))::text, ((SELECT through_at IS NULL FROM merger_handoff.pr_ingest_state))::boolean, false
    UNION ALL SELECT 'R10 state generation = its value at the backup + 1'::text, (SELECT generation + 1 FROM pr_ledger_backup_20261225.pr_ingest_state)::text, ((SELECT generation FROM merger_handoff.pr_ingest_state))::text, ((SELECT generation FROM merger_handoff.pr_ingest_state) = (SELECT generation + 1 FROM pr_ledger_backup_20261225.pr_ingest_state))::boolean, false
    UNION ALL SELECT 'R11 prs, paths, files as at the backup'::text, (SELECT count(*) FROM pr_ledger_backup_20261225.pr_ingest_pr)::text || ', ' || (SELECT count(*) FROM pr_ledger_backup_20261225.pr_ingest_path)::text || ', ' || (SELECT count(*) FROM pr_ledger_backup_20261225.pr_ingest_file)::text::text, ((SELECT count(*) FROM merger_handoff.pr_ingest_pr)::text || ', ' || (SELECT count(*) FROM merger_handoff.pr_ingest_path)::text || ', ' || (SELECT count(*) FROM merger_handoff.pr_ingest_file)::text)::text, ((SELECT count(*) FROM merger_handoff.pr_ingest_pr) = (SELECT count(*) FROM pr_ledger_backup_20261225.pr_ingest_pr) AND (SELECT count(*) FROM merger_handoff.pr_ingest_path) = (SELECT count(*) FROM pr_ledger_backup_20261225.pr_ingest_path) AND (SELECT count(*) FROM merger_handoff.pr_ingest_file) = (SELECT count(*) FROM pr_ledger_backup_20261225.pr_ingest_file))::boolean, false
    UNION ALL SELECT 'R12 rewind_prs'::text, 0::text, ((SELECT count(*) FROM merger_handoff.pr_ingest_pr WHERE pr > 999999999))::text, ((SELECT count(*) FROM merger_handoff.pr_ingest_pr WHERE pr > 999999999) = 0)::boolean, false
) r(item, expected, actual, pass, eq)) q;
