-- backup.sql -- NOT RUN. Written by reading only (25 Dec 2026).
-- Julian's condition 1: every table the reset touches is copied into the dated schema pr_ledger_backup_20261225:
-- pr_ingest_pr, pr_ingest_path, pr_ingest_file, pr_ingest_gone, pr_ingest_ledger, pr_ingest_state AND
-- pr_ingest_path_040_backup; counts and a checksum per table are compared (inside the transaction, and again in the
-- result). The checksum is his, on MORE columns: md5 of string_agg over the rows in primary-key order, each row
-- whole (so filing_at, absent_at, listed_at, and the ledger and state rows whole, are all in it).
-- It is NOT a pg_dump: the copies live in the same database. It changes nothing in merger_handoff (SHARE locks: readers
-- go on, a ledger writer waits a few seconds). The publisher's tables are neither read nor locked.
-- HOW TO RUN: as ONE call of plain "execute SQL" (autocommit; the text has its own BEGIN and COMMIT), as role
-- postgres. NOT "apply migration" (it wraps the text in a transaction of its own and returns no result set).
-- The call shows the LAST statement's result: one row, one JSON value {file, all_pass, failed, lines}.
-- A FAILURE MID-WAY LEAVES NOTHING: schema, copies and all are in one transaction (the in-transaction check E1
-- raises when a copy differs from its table). It refuses to run twice (the schema exists): an earlier backup is
-- never overwritten.
-- WHEN: .github/pr-ingest off, green off-mode run, no run queued or in progress, not within 5 minutes after :07/:37.
BEGIN;
SET LOCAL lock_timeout = '10s';                     -- a lock not had in 10 s: error, nothing changed
SET LOCAL statement_timeout = '45s';                -- per statement; the API gives up after about a minute
SET LOCAL transaction_timeout = '50s';              -- [?] PostgreSQL 17: the whole transaction; then rollback
SET LOCAL idle_in_transaction_session_timeout = '30s';
SET LOCAL TimeZone = 'UTC';                         -- the checksums read timestamps as text: one zone everywhere
SET LOCAL DateStyle = 'ISO, MDY';

CREATE SCHEMA pr_ledger_backup_20261225;
REVOKE ALL ON SCHEMA pr_ledger_backup_20261225 FROM PUBLIC;
COMMENT ON SCHEMA pr_ledger_backup_20261225 IS
    'Copy of merger_handoff.pr_ingest_* taken before the 040 reset. Same database: not a pg_dump. The only way back to the state before the reset: keep it until the new sweep and its first catch-up are done.';

-- the writers' lock order (040 lines 110-119): state, pr, path, file, then ledger, then gone
LOCK TABLE merger_handoff.pr_ingest_state, merger_handoff.pr_ingest_pr, merger_handoff.pr_ingest_path, merger_handoff.pr_ingest_file IN SHARE MODE;
LOCK TABLE merger_handoff.pr_ingest_ledger IN SHARE MODE;
LOCK TABLE merger_handoff.pr_ingest_gone IN SHARE MODE;
LOCK TABLE merger_handoff.pr_ingest_path_040_backup IN SHARE MODE;

-- plain copies: same columns, same order, same types; no index, constraint, trigger or grant
CREATE TABLE pr_ledger_backup_20261225.pr_ingest_state AS TABLE merger_handoff.pr_ingest_state;
CREATE TABLE pr_ledger_backup_20261225.pr_ingest_ledger AS TABLE merger_handoff.pr_ingest_ledger;
CREATE TABLE pr_ledger_backup_20261225.pr_ingest_pr AS TABLE merger_handoff.pr_ingest_pr;
CREATE TABLE pr_ledger_backup_20261225.pr_ingest_path AS TABLE merger_handoff.pr_ingest_path;
CREATE TABLE pr_ledger_backup_20261225.pr_ingest_file AS TABLE merger_handoff.pr_ingest_file;
CREATE TABLE pr_ledger_backup_20261225.pr_ingest_gone AS TABLE merger_handoff.pr_ingest_gone;
CREATE TABLE pr_ledger_backup_20261225.pr_ingest_path_040_backup AS TABLE merger_handoff.pr_ingest_path_040_backup;

-- the grants of every named role (not PUBLIC, not the owner) on the pr_ingest tables and functions and the schema
CREATE TABLE pr_ledger_backup_20261225.acl_before AS
SELECT 'table'::text AS kind, c.relname::text AS name, array(SELECT e.grantee::regrole::text || ':' || e.privilege_type || CASE WHEN e.is_grantable THEN '*' ELSE '' END FROM aclexplode(coalesce(c.relacl, '{}'::aclitem[])) e WHERE e.grantee <> 0 AND e.grantee <> c.relowner ORDER BY 1)::text AS acl_named,
       c.relacl::text AS acl_raw
FROM pg_class c
WHERE c.relnamespace = 'merger_handoff'::regnamespace AND c.relkind IN ('r', 'v') AND c.relname LIKE 'pr\_ingest\_%'
UNION ALL
SELECT 'function', f.proname::text || '(' || pg_get_function_identity_arguments(f.oid) || ')',
       array(SELECT e.grantee::regrole::text || ':' || e.privilege_type || CASE WHEN e.is_grantable THEN '*' ELSE '' END FROM aclexplode(coalesce(f.proacl, '{}'::aclitem[])) e WHERE e.grantee <> 0 AND e.grantee <> f.proowner ORDER BY 1)::text, f.proacl::text
FROM pg_proc f WHERE f.pronamespace = 'merger_handoff'::regnamespace AND f.proname LIKE 'pr\_ingest\_%'
UNION ALL
SELECT 'schema', ns.nspname::text, array(SELECT e.grantee::regrole::text || ':' || e.privilege_type || CASE WHEN e.is_grantable THEN '*' ELSE '' END FROM aclexplode(coalesce(ns.nspacl, '{}'::aclitem[])) e WHERE e.grantee <> 0 AND e.grantee <> ns.nspowner ORDER BY 1)::text, ns.nspacl::text
FROM pg_namespace ns WHERE ns.nspname = 'merger_handoff';
-- the PR's own "ledger_ok" query (docs step 3, check.sql), one line per login
CREATE TABLE pr_ledger_backup_20261225.ledger_ok_before AS
SELECT r.rolname, bool_and(has_table_privilege(r.oid, 'merger_handoff.' || t.name, p.name))
       AND has_function_privilege(r.oid, 'merger_handoff.pr_ingest_page(jsonb)', 'EXECUTE')
       AND has_function_privilege(r.oid, 'merger_handoff.pr_ingest_begin(bigint)', 'EXECUTE') AS ledger_ok
FROM pg_roles r, (VALUES ('pr_ingest_ledger'), ('pr_ingest_state'), ('pr_ingest_gone'), ('pr_ingest_pr'),
                         ('pr_ingest_path'), ('pr_ingest_file')) t(name),
     (VALUES ('SELECT'), ('UPDATE'), ('INSERT')) p(name)
WHERE r.rolcanlogin AND NOT r.rolsuper AND has_schema_privilege(r.oid, 'merger_handoff', 'USAGE')
  AND NOT (p.name = 'INSERT' AND t.name IN ('pr_ingest_ledger', 'pr_ingest_state'))
GROUP BY r.oid, r.rolname;
-- what was copied, when, by whom, with each copy's checksum (computed with TimeZone UTC)
CREATE TABLE pr_ledger_backup_20261225.manifest AS
    SELECT clock_timestamp() AS taken_at, current_user::text AS taken_by, current_setting('server_version') AS server,
           pg_database_size(current_database()) AS database_bytes, m.*
    FROM (
        SELECT 'pr_ingest_state'::text AS table_name, (SELECT count(*) FROM pr_ledger_backup_20261225.pr_ingest_state) AS row_count, (SELECT md5(coalesce(string_agg(x::text, E'\n' ORDER BY x.singleton), '')) FROM pr_ledger_backup_20261225.pr_ingest_state x) AS checksum
        UNION ALL SELECT 'pr_ingest_ledger'::text AS table_name, (SELECT count(*) FROM pr_ledger_backup_20261225.pr_ingest_ledger) AS row_count, (SELECT md5(coalesce(string_agg(x::text, E'\n' ORDER BY x.singleton), '')) FROM pr_ledger_backup_20261225.pr_ingest_ledger x) AS checksum
        UNION ALL SELECT 'pr_ingest_pr'::text AS table_name, (SELECT count(*) FROM pr_ledger_backup_20261225.pr_ingest_pr) AS row_count, (SELECT md5(coalesce(string_agg(x::text, E'\n' ORDER BY x.pr), '')) FROM pr_ledger_backup_20261225.pr_ingest_pr x) AS checksum
        UNION ALL SELECT 'pr_ingest_path'::text AS table_name, (SELECT count(*) FROM pr_ledger_backup_20261225.pr_ingest_path) AS row_count, (SELECT md5(coalesce(string_agg(x::text, E'\n' ORDER BY x.pr, x.path COLLATE "C"), '')) FROM pr_ledger_backup_20261225.pr_ingest_path x) AS checksum
        UNION ALL SELECT 'pr_ingest_file'::text AS table_name, (SELECT count(*) FROM pr_ledger_backup_20261225.pr_ingest_file) AS row_count, (SELECT md5(coalesce(string_agg(x::text, E'\n' ORDER BY x.pr, (x.head)::text COLLATE "C", x.path COLLATE "C"), '')) FROM pr_ledger_backup_20261225.pr_ingest_file x) AS checksum
        UNION ALL SELECT 'pr_ingest_gone'::text AS table_name, (SELECT count(*) FROM pr_ledger_backup_20261225.pr_ingest_gone) AS row_count, (SELECT md5(coalesce(string_agg(x::text, E'\n' ORDER BY x.pr), '')) FROM pr_ledger_backup_20261225.pr_ingest_gone x) AS checksum
        UNION ALL SELECT 'pr_ingest_path_040_backup'::text AS table_name, (SELECT count(*) FROM pr_ledger_backup_20261225.pr_ingest_path_040_backup) AS row_count, (SELECT md5(coalesce(string_agg(x::text, E'\n' ORDER BY x.pr, x.path COLLATE "C"), '')) FROM pr_ledger_backup_20261225.pr_ingest_path_040_backup x) AS checksum
    ) m;

-- E1: every copy equals its table, now, under the locks; else everything above is undone
DO $e1$
declare
    v_tb record; v_n_live bigint; v_n_copy bigint; v_c_live text; v_c_copy text;
begin
    for v_tb in select * from (values ('pr_ingest_state', 'x.singleton'), ('pr_ingest_pr', 'x.pr'), ('pr_ingest_path', 'x.pr, x.path COLLATE "C"'), ('pr_ingest_file', 'x.pr, (x.head)::text COLLATE "C", x.path COLLATE "C"'), ('pr_ingest_gone', 'x.pr'), ('pr_ingest_path_040_backup', 'x.pr, x.path COLLATE "C"')) v(t, ord) loop
        execute format($q$select count(*), md5(coalesce(string_agg(x::text, E'\n' order by %s), '')) from %I.%I x$q$,
                       v_tb.ord, 'merger_handoff', v_tb.t) into v_n_live, v_c_live;
        execute format($q$select count(*), md5(coalesce(string_agg(x::text, E'\n' order by %s), '')) from %I.%I x$q$,
                       v_tb.ord, 'pr_ledger_backup_20261225', v_tb.t) into v_n_copy, v_c_copy;
        if v_n_live <> v_n_copy or v_c_live <> v_c_copy then
            raise exception 'E1: the copy of % differs from the table (% rows live, % copied): nothing kept', v_tb.t, v_n_live, v_n_copy;
        end if;
    end loop;
    if (select x::text from merger_handoff.pr_ingest_ledger x) is distinct from (select x::text from pr_ledger_backup_20261225.pr_ingest_ledger x) then
        raise exception 'E1: the copy of pr_ingest_ledger differs from the table: nothing kept';
    end if;
end $e1$;
COMMIT;

SELECT json_build_object('file', 'backup.sql', 'all_pass', coalesce(bool_and(q.pass), false),
           'failed', coalesce(json_agg(q.item ORDER BY q.item) FILTER (WHERE q.pass IS FALSE), '[]'::json),
           'lines', json_agg(json_build_object('item', q.item, 'expected', q.expected, 'actual', q.actual,
                                               'pass', q.pass) ORDER BY q.item)) AS result
FROM (SELECT r.item, r.expected, r.actual, CASE WHEN r.eq THEN r.expected = r.actual ELSE r.pass END AS pass
      FROM (
    SELECT 'B1a pr_ingest_state: rows, live = copy'::text, (SELECT count(*) FROM pr_ledger_backup_20261225.pr_ingest_state)::text, ((SELECT count(*) FROM merger_handoff.pr_ingest_state))::text, (NULL)::boolean, true
    UNION ALL SELECT 'B1b pr_ingest_state: checksum, live = copy'::text, (SELECT md5(coalesce(string_agg(x::text, E'\n' ORDER BY x.singleton), '')) FROM pr_ledger_backup_20261225.pr_ingest_state x)::text, ((SELECT md5(coalesce(string_agg(x::text, E'\n' ORDER BY x.singleton), '')) FROM merger_handoff.pr_ingest_state x))::text, (NULL)::boolean, true
    UNION ALL SELECT 'B1c pr_ingest_state: rows as read on 25 Dec'::text, 1::text, ((SELECT count(*) FROM pr_ledger_backup_20261225.pr_ingest_state))::text, ((SELECT count(*) FROM pr_ledger_backup_20261225.pr_ingest_state) = 1)::boolean, false
    UNION ALL SELECT 'B2a pr_ingest_ledger: rows, live = copy'::text, (SELECT count(*) FROM pr_ledger_backup_20261225.pr_ingest_ledger)::text, ((SELECT count(*) FROM merger_handoff.pr_ingest_ledger))::text, (NULL)::boolean, true
    UNION ALL SELECT 'B2b pr_ingest_ledger: checksum, live = copy (the four pace_* columns aside)'::text, (SELECT md5(coalesce(string_agg((to_jsonb(x) - '{pace_hour,pace_github,pace_site,pace_page_at}'::text[])::text, E'\n' ORDER BY x.singleton), '')) FROM pr_ledger_backup_20261225.pr_ingest_ledger x)::text, ((SELECT md5(coalesce(string_agg((to_jsonb(x) - '{pace_hour,pace_github,pace_site,pace_page_at}'::text[])::text, E'\n' ORDER BY x.singleton), '')) FROM merger_handoff.pr_ingest_ledger x))::text, (NULL)::boolean, true
    UNION ALL SELECT 'B2c pr_ingest_ledger: rows as read on 25 Dec'::text, 1::text, ((SELECT count(*) FROM pr_ledger_backup_20261225.pr_ingest_ledger))::text, ((SELECT count(*) FROM pr_ledger_backup_20261225.pr_ingest_ledger) = 1)::boolean, false
    UNION ALL SELECT 'B3a pr_ingest_pr: rows, live = copy'::text, (SELECT count(*) FROM pr_ledger_backup_20261225.pr_ingest_pr)::text, ((SELECT count(*) FROM merger_handoff.pr_ingest_pr))::text, (NULL)::boolean, true
    UNION ALL SELECT 'B3b pr_ingest_pr: checksum, live = copy'::text, (SELECT md5(coalesce(string_agg(x::text, E'\n' ORDER BY x.pr), '')) FROM pr_ledger_backup_20261225.pr_ingest_pr x)::text, ((SELECT md5(coalesce(string_agg(x::text, E'\n' ORDER BY x.pr), '')) FROM merger_handoff.pr_ingest_pr x))::text, (NULL)::boolean, true
    UNION ALL SELECT 'B3c pr_ingest_pr: rows as read on 25 Dec'::text, 51628::text, ((SELECT count(*) FROM pr_ledger_backup_20261225.pr_ingest_pr))::text, ((SELECT count(*) FROM pr_ledger_backup_20261225.pr_ingest_pr) = 51628)::boolean, false
    UNION ALL SELECT 'B4a pr_ingest_path: rows, live = copy'::text, (SELECT count(*) FROM pr_ledger_backup_20261225.pr_ingest_path)::text, ((SELECT count(*) FROM merger_handoff.pr_ingest_path))::text, (NULL)::boolean, true
    UNION ALL SELECT 'B4b pr_ingest_path: checksum, live = copy'::text, (SELECT md5(coalesce(string_agg(x::text, E'\n' ORDER BY x.pr, x.path COLLATE "C"), '')) FROM pr_ledger_backup_20261225.pr_ingest_path x)::text, ((SELECT md5(coalesce(string_agg(x::text, E'\n' ORDER BY x.pr, x.path COLLATE "C"), '')) FROM merger_handoff.pr_ingest_path x))::text, (NULL)::boolean, true
    UNION ALL SELECT 'B4c pr_ingest_path: rows as read on 25 Dec'::text, 120969::text, ((SELECT count(*) FROM pr_ledger_backup_20261225.pr_ingest_path))::text, ((SELECT count(*) FROM pr_ledger_backup_20261225.pr_ingest_path) = 120969)::boolean, false
    UNION ALL SELECT 'B5a pr_ingest_file: rows, live = copy'::text, (SELECT count(*) FROM pr_ledger_backup_20261225.pr_ingest_file)::text, ((SELECT count(*) FROM merger_handoff.pr_ingest_file))::text, (NULL)::boolean, true
    UNION ALL SELECT 'B5b pr_ingest_file: checksum, live = copy'::text, (SELECT md5(coalesce(string_agg(x::text, E'\n' ORDER BY x.pr, (x.head)::text COLLATE "C", x.path COLLATE "C"), '')) FROM pr_ledger_backup_20261225.pr_ingest_file x)::text, ((SELECT md5(coalesce(string_agg(x::text, E'\n' ORDER BY x.pr, (x.head)::text COLLATE "C", x.path COLLATE "C"), '')) FROM merger_handoff.pr_ingest_file x))::text, (NULL)::boolean, true
    UNION ALL SELECT 'B5c pr_ingest_file: rows as read on 25 Dec'::text, 120978::text, ((SELECT count(*) FROM pr_ledger_backup_20261225.pr_ingest_file))::text, ((SELECT count(*) FROM pr_ledger_backup_20261225.pr_ingest_file) = 120978)::boolean, false
    UNION ALL SELECT 'B6a pr_ingest_gone: rows, live = copy'::text, (SELECT count(*) FROM pr_ledger_backup_20261225.pr_ingest_gone)::text, ((SELECT count(*) FROM merger_handoff.pr_ingest_gone))::text, (NULL)::boolean, true
    UNION ALL SELECT 'B6b pr_ingest_gone: checksum, live = copy'::text, (SELECT md5(coalesce(string_agg(x::text, E'\n' ORDER BY x.pr), '')) FROM pr_ledger_backup_20261225.pr_ingest_gone x)::text, ((SELECT md5(coalesce(string_agg(x::text, E'\n' ORDER BY x.pr), '')) FROM merger_handoff.pr_ingest_gone x))::text, (NULL)::boolean, true
    UNION ALL SELECT 'B6c pr_ingest_gone: rows as read on 25 Dec'::text, 51::text, ((SELECT count(*) FROM pr_ledger_backup_20261225.pr_ingest_gone))::text, ((SELECT count(*) FROM pr_ledger_backup_20261225.pr_ingest_gone) = 51)::boolean, false
    UNION ALL SELECT 'B7a pr_ingest_path_040_backup: rows, live = copy'::text, (SELECT count(*) FROM pr_ledger_backup_20261225.pr_ingest_path_040_backup)::text, ((SELECT count(*) FROM merger_handoff.pr_ingest_path_040_backup))::text, (NULL)::boolean, true
    UNION ALL SELECT 'B7b pr_ingest_path_040_backup: checksum, live = copy'::text, (SELECT md5(coalesce(string_agg(x::text, E'\n' ORDER BY x.pr, x.path COLLATE "C"), '')) FROM pr_ledger_backup_20261225.pr_ingest_path_040_backup x)::text, ((SELECT md5(coalesce(string_agg(x::text, E'\n' ORDER BY x.pr, x.path COLLATE "C"), '')) FROM merger_handoff.pr_ingest_path_040_backup x))::text, (NULL)::boolean, true
    UNION ALL SELECT 'B7c pr_ingest_path_040_backup: rows as read on 25 Dec'::text, 25124::text, ((SELECT count(*) FROM pr_ledger_backup_20261225.pr_ingest_path_040_backup))::text, ((SELECT count(*) FROM pr_ledger_backup_20261225.pr_ingest_path_040_backup) = 25124)::boolean, false
    UNION ALL SELECT 'B8 copies carry no grant'::text, 0::text, ((SELECT count(*) FROM pg_class c WHERE c.relnamespace = 'pr_ledger_backup_20261225'::regnamespace AND c.relacl IS NOT NULL))::text, ((SELECT count(*) FROM pg_class c WHERE c.relnamespace = 'pr_ledger_backup_20261225'::regnamespace AND c.relacl IS NOT NULL) = 0)::boolean, false
    UNION ALL SELECT 'B9 tables in the backup schema'::text, 10::text, ((SELECT count(*) FROM pg_class c WHERE c.relnamespace = 'pr_ledger_backup_20261225'::regnamespace AND c.relkind = 'r'))::text, ((SELECT count(*) FROM pg_class c WHERE c.relnamespace = 'pr_ledger_backup_20261225'::regnamespace AND c.relkind = 'r') = 10)::boolean, false
    UNION ALL SELECT 'Bi size of the copies (information)'::text, '-'::text, ((SELECT pg_size_pretty(sum(pg_total_relation_size(c.oid))) FROM pg_class c WHERE c.relnamespace = 'pr_ledger_backup_20261225'::regnamespace AND c.relkind = 'r'))::text, (NULL)::boolean, false
    UNION ALL SELECT 'Bj size of the database (information)'::text, '-'::text, (pg_size_pretty(pg_database_size(current_database())))::text, (NULL)::boolean, false
) r(item, expected, actual, pass, eq)) q;
-- To remove the backup later, only when asked: DROP SCHEMA pr_ledger_backup_20261225 CASCADE;
--   (CASCADE there drops only the ten tables inside that schema; nothing in merger_handoff depends on them.)
