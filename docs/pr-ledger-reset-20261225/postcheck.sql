-- postcheck.sql -- NOT RUN. Read only: ONE SELECT, one JSON value {file, all_pass, failed, lines}.
-- Julian's condition 2, second half: the PR's check.sql again (C01-C11: owner_ok, revision 10, rewind_hold f,
-- rewind_prs 0, ledger_ok, counts), the docs' step 5 (D01-D04), "store_gen +1" (D05), "the grants unchanged" (C05,
-- the PR's ledger_ok for the ledger's login; C06, the same for every login against the backup; C07, every named
-- role's grants on tables, functions and schema against the backup), and what else the reset must have left.
-- Run it right after reset.sql and BEFORE .github/pr-ingest goes back to shadow (a shadow run moves store_gen and
-- generation at once: D05 and D06 then fail for that reason only).
-- BEFORE the reset D01, D03, D04, D05, D06, D08, D11-D13 fail: that is how to tell "not reset" from "reset" when the
-- reset call gave no clear answer.
-- HOW TO RUN: plain "execute SQL". Nothing is written; a failure leaves nothing.
-- [?] D14 reads the publisher's table schema_version (a plain read); 040 lines 398-400 use these column names.
SELECT json_build_object('file', 'postcheck.sql', 'all_pass', coalesce(bool_and(q.pass), false),
           'failed', coalesce(json_agg(q.item ORDER BY q.item) FILTER (WHERE q.pass IS FALSE), '[]'::json),
           'lines', json_agg(json_build_object('item', q.item, 'expected', q.expected, 'actual', q.actual,
                                               'pass', q.pass) ORDER BY q.item)) AS result
FROM (SELECT r.item, r.expected, r.actual, CASE WHEN r.eq THEN r.expected = r.actual ELSE r.pass END AS pass
      FROM (
    SELECT 'C01 owner_ok (this login owns the pr_ingest tables and functions)'::text, 'true'::text, (((SELECT bool_and(pg_has_role(current_user, c.relowner, 'USAGE')) FROM pg_class c
   WHERE c.relnamespace = 'merger_handoff'::regnamespace AND c.relname LIKE 'pr\_ingest\_%' AND c.relkind = 'r')
  AND (SELECT bool_and(pg_has_role(current_user, f.proowner, 'USAGE')) FROM pg_proc f
   WHERE f.pronamespace = 'merger_handoff'::regnamespace AND f.proname LIKE 'pr\_ingest\_%')))::text, (((SELECT bool_and(pg_has_role(current_user, c.relowner, 'USAGE')) FROM pg_class c
   WHERE c.relnamespace = 'merger_handoff'::regnamespace AND c.relname LIKE 'pr\_ingest\_%' AND c.relkind = 'r')
  AND (SELECT bool_and(pg_has_role(current_user, f.proowner, 'USAGE')) FROM pg_proc f
   WHERE f.pronamespace = 'merger_handoff'::regnamespace AND f.proname LIKE 'pr\_ingest\_%')))::boolean, false
    UNION ALL SELECT 'C02 revision'::text, 10::text, ((SELECT revision FROM merger_handoff.pr_ingest_ledger))::text, ((SELECT revision = 10 FROM merger_handoff.pr_ingest_ledger))::boolean, false
    UNION ALL SELECT 'C03 rewind_hold'::text, 'false'::text, ((SELECT rewind_hold FROM merger_handoff.pr_ingest_ledger))::text, ((SELECT NOT rewind_hold FROM merger_handoff.pr_ingest_ledger))::boolean, false
    UNION ALL SELECT 'C04 rewind_prs (PRs above 999,999,999)'::text, 0::text, ((SELECT count(*) FROM merger_handoff.pr_ingest_pr WHERE pr > 999999999))::text, ((SELECT count(*) FROM merger_handoff.pr_ingest_pr WHERE pr > 999999999) = 0)::boolean, false
    UNION ALL SELECT 'C05 ledger_ok for oma_merger_writer (the PRs query)'::text, 'true'::text, (coalesce((SELECT q.ledger_ok FROM (SELECT r.rolname, bool_and(has_table_privilege(r.oid, 'merger_handoff.' || t.name, p.name))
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
    UNION ALL SELECT 'C06 ledger_ok of every login as at the backup'::text, 'true'::text, (NOT EXISTS ((SELECT rolname::text, ledger_ok FROM pr_ledger_backup_20261225.ledger_ok_before EXCEPT SELECT q.rolname::text, q.ledger_ok FROM (SELECT r.rolname, bool_and(has_table_privilege(r.oid, 'merger_handoff.' || t.name, p.name))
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
    UNION ALL SELECT 'C07 grants of named roles changed since the backup'::text, 0::text, ((SELECT count(*) FROM pr_ledger_backup_20261225.acl_before o LEFT JOIN (SELECT 'table'::text AS kind, c.relname::text AS name, array(SELECT e.grantee::regrole::text || ':' || e.privilege_type || CASE WHEN e.is_grantable THEN '*' ELSE '' END FROM aclexplode(coalesce(c.relacl, '{}'::aclitem[])) e WHERE e.grantee <> 0 AND e.grantee <> c.relowner ORDER BY 1)::text AS acl_named,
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
    UNION ALL SELECT 'C08 prs as at the backup'::text, (SELECT count(*) FROM pr_ledger_backup_20261225.pr_ingest_pr)::text, ((SELECT count(*) FROM merger_handoff.pr_ingest_pr))::text, ((SELECT count(*) FROM merger_handoff.pr_ingest_pr) = (SELECT count(*) FROM pr_ledger_backup_20261225.pr_ingest_pr))::boolean, false
    UNION ALL SELECT 'C09 paths as at the backup'::text, (SELECT count(*) FROM pr_ledger_backup_20261225.pr_ingest_path)::text, ((SELECT count(*) FROM merger_handoff.pr_ingest_path))::text, ((SELECT count(*) FROM merger_handoff.pr_ingest_path) = (SELECT count(*) FROM pr_ledger_backup_20261225.pr_ingest_path))::boolean, false
    UNION ALL SELECT 'C10 files as at the backup'::text, (SELECT count(*) FROM pr_ledger_backup_20261225.pr_ingest_file)::text, ((SELECT count(*) FROM merger_handoff.pr_ingest_file))::text, ((SELECT count(*) FROM merger_handoff.pr_ingest_file) = (SELECT count(*) FROM pr_ledger_backup_20261225.pr_ingest_file))::boolean, false
    UNION ALL SELECT 'C11 the six store-generation triggers, enabled'::text, 6::text, ((SELECT count(*) FROM pg_trigger g JOIN pg_class c ON c.oid = g.tgrelid
   WHERE NOT g.tgisinternal AND g.tgenabled = 'O' AND c.relnamespace = 'merger_handoff'::regnamespace
     AND (g.tgname = 'pr_ingest_store_gen' AND c.relname IN ('pr_ingest_pr', 'pr_ingest_path', 'pr_ingest_file',
                                                            'pr_ingest_gone', 'pr_ingest_state')
          OR g.tgname = 'pr_ingest_ledger_gen' AND c.relname = 'pr_ingest_ledger')))::text, ((SELECT count(*) FROM pg_trigger g JOIN pg_class c ON c.oid = g.tgrelid
   WHERE NOT g.tgisinternal AND g.tgenabled = 'O' AND c.relnamespace = 'merger_handoff'::regnamespace
     AND (g.tgname = 'pr_ingest_store_gen' AND c.relname IN ('pr_ingest_pr', 'pr_ingest_path', 'pr_ingest_file',
                                                            'pr_ingest_gone', 'pr_ingest_state')
          OR g.tgname = 'pr_ingest_ledger_gen' AND c.relname = 'pr_ingest_ledger')) = 6)::boolean, false
    UNION ALL SELECT 'D01 from_sweep = sweep + 1'::text, (SELECT sweep + 1 FROM merger_handoff.pr_ingest_state)::text, ((SELECT from_sweep FROM merger_handoff.pr_ingest_ledger))::text, ((SELECT from_sweep FROM merger_handoff.pr_ingest_ledger) = (SELECT sweep + 1 FROM merger_handoff.pr_ingest_state))::boolean, false
    UNION ALL SELECT 'D02 caught_up_sweep'::text, 0::text, ((SELECT caught_up_sweep FROM merger_handoff.pr_ingest_ledger))::text, ((SELECT caught_up_sweep = 0 FROM merger_handoff.pr_ingest_ledger))::boolean, false
    UNION ALL SELECT 'D03 through_at'::text, 'empty'::text, ((SELECT coalesce(through_at::text, 'empty') FROM merger_handoff.pr_ingest_state))::text, ((SELECT through_at IS NULL FROM merger_handoff.pr_ingest_state))::boolean, false
    UNION ALL SELECT 'D04 gone'::text, 0::text, ((SELECT count(*) FROM merger_handoff.pr_ingest_gone))::text, ((SELECT count(*) FROM merger_handoff.pr_ingest_gone) = 0)::boolean, false
    UNION ALL SELECT 'D05 store_gen = its value at the backup + 1'::text, (SELECT store_gen + 1 FROM pr_ledger_backup_20261225.pr_ingest_ledger)::text, ((SELECT store_gen FROM merger_handoff.pr_ingest_ledger))::text, ((SELECT store_gen FROM merger_handoff.pr_ingest_ledger) = (SELECT store_gen + 1 FROM pr_ledger_backup_20261225.pr_ingest_ledger))::boolean, false
    UNION ALL SELECT 'D06 state generation = its value at the backup + 1'::text, (SELECT generation + 1 FROM pr_ledger_backup_20261225.pr_ingest_state)::text, ((SELECT generation FROM merger_handoff.pr_ingest_state))::text, ((SELECT generation FROM merger_handoff.pr_ingest_state) = (SELECT generation + 1 FROM pr_ledger_backup_20261225.pr_ingest_state))::boolean, false
    UNION ALL SELECT 'D07 no sweep in flight (cursor, scan_started, last_created)'::text, 'empty'::text, ((SELECT coalesce(cursor, scan_started::text, last_created::text, 'empty') FROM merger_handoff.pr_ingest_state))::text, ((SELECT cursor IS NULL AND scan_started IS NULL AND last_created IS NULL FROM merger_handoff.pr_ingest_state))::boolean, false
    UNION ALL SELECT 'D08 claim and coverage cleared (caught_up_through, coverage_from, verified_main, main_tip, sweep_of)'::text, 'empty'::text, ((SELECT coalesce(caught_up_through::text, coverage_from::text, verified_main::text, main_tip::text, sweep_of::text, 'empty') FROM merger_handoff.pr_ingest_ledger))::text, ((SELECT caught_up_through IS NULL AND coverage_from IS NULL AND verified_main IS NULL AND main_tip IS NULL AND sweep_of IS NULL FROM merger_handoff.pr_ingest_ledger))::boolean, false
    UNION ALL SELECT 'D09 sweep and complete_sweep as at the backup'::text, (SELECT sweep::text || ', ' || complete_sweep::text FROM pr_ledger_backup_20261225.pr_ingest_state)::text, ((SELECT sweep::text || ', ' || complete_sweep::text FROM merger_handoff.pr_ingest_state))::text, ((SELECT sweep FROM merger_handoff.pr_ingest_state) = (SELECT sweep FROM pr_ledger_backup_20261225.pr_ingest_state) AND (SELECT complete_sweep FROM merger_handoff.pr_ingest_state) = (SELECT complete_sweep FROM pr_ledger_backup_20261225.pr_ingest_state))::boolean, false
    UNION ALL SELECT 'D10 pr_ingest_file untouched: checksum = copy'::text, (SELECT md5(coalesce(string_agg(x::text, E'\n' ORDER BY x.pr, (x.head)::text COLLATE "C", x.path COLLATE "C"), '')) FROM pr_ledger_backup_20261225.pr_ingest_file x)::text, ((SELECT md5(coalesce(string_agg(x::text, E'\n' ORDER BY x.pr, (x.head)::text COLLATE "C", x.path COLLATE "C"), '')) FROM merger_handoff.pr_ingest_file x))::text, (NULL)::boolean, true
    UNION ALL SELECT 'D11 paths whose filing time is not their PRs creation, or marked absent'::text, 0::text, ((SELECT count(*) FROM merger_handoff.pr_ingest_path a JOIN merger_handoff.pr_ingest_pr b ON b.pr = a.pr WHERE a.filing_at IS DISTINCT FROM b.created_at OR a.absent_at IS NOT NULL))::text, ((SELECT count(*) FROM merger_handoff.pr_ingest_path a JOIN merger_handoff.pr_ingest_pr b ON b.pr = a.pr WHERE a.filing_at IS DISTINCT FROM b.created_at OR a.absent_at IS NOT NULL) = 0)::boolean, false
    UNION ALL SELECT 'D12 PRs with a listing time'::text, 0::text, ((SELECT count(*) FROM merger_handoff.pr_ingest_pr WHERE listed_at IS NOT NULL))::text, ((SELECT count(*) FROM merger_handoff.pr_ingest_pr WHERE listed_at IS NOT NULL) = 0)::boolean, false
    UNION ALL SELECT 'D13 paths missing from 040s own filing backup'::text, 0::text, ((SELECT count(*) FROM merger_handoff.pr_ingest_path a WHERE NOT EXISTS (SELECT FROM merger_handoff.pr_ingest_path_040_backup b WHERE b.pr = a.pr AND b.path = a.path)))::text, ((SELECT count(*) FROM merger_handoff.pr_ingest_path a WHERE NOT EXISTS (SELECT FROM merger_handoff.pr_ingest_path_040_backup b WHERE b.pr = a.pr AND b.path = a.path)) = 0)::boolean, false
    UNION ALL SELECT 'D14 schema_version says 040 revision 10'::text, 10::text, (coalesce((SELECT max(revision)::text FROM merger_handoff.schema_version WHERE migration = '040'), 'no line'))::text, (coalesce((SELECT max(revision) = 10 FROM merger_handoff.schema_version WHERE migration = '040'), false))::boolean, false
    UNION ALL SELECT 'Di filings_backup rows now (information; it was 25,124)'::text, '= paths'::text, ((SELECT count(*) FROM merger_handoff.pr_ingest_path_040_backup))::text, (NULL)::boolean, false
) r(item, expected, actual, pass, eq)) q;
