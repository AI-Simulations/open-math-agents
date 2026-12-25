-- precheck.sql -- NOT RUN. Read only: ONE SELECT, one JSON value {file, all_pass, failed, lines}.
-- The PR's check.sql (docs step 3 at d33c7dce: owner_ok, revision, rewind_hold, rewind_prs, the counts, ledger_ok),
-- as pass/fail lines, plus what must hold just BEFORE the reset. Run it right before reset.sql; go on only with
-- all_pass = true. (reset.sql repeats C01-C07, C12, C13 under its own locks and refuses to start otherwise.)
-- HOW TO RUN: plain "execute SQL". Nothing is written; a failure leaves nothing. It needs the schema of backup.sql.
SELECT json_build_object('file', 'precheck.sql', 'all_pass', coalesce(bool_and(q.pass), false),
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
    UNION ALL SELECT 'C12 released (operator releases in pr_ingest_gone)'::text, 0::text, ((SELECT count(*) FROM merger_handoff.pr_ingest_gone WHERE released_at IS NOT NULL))::text, ((SELECT count(*) FROM merger_handoff.pr_ingest_gone WHERE released_at IS NOT NULL) = 0)::boolean, false
    UNION ALL SELECT 'C13 store_gen and generation as at the backup'::text, (SELECT store_gen::text FROM pr_ledger_backup_20261225.pr_ingest_ledger) || ', ' || (SELECT generation::text FROM pr_ledger_backup_20261225.pr_ingest_state)::text, ((SELECT store_gen::text FROM merger_handoff.pr_ingest_ledger) || ', ' || (SELECT generation::text FROM merger_handoff.pr_ingest_state))::text, ((SELECT store_gen FROM merger_handoff.pr_ingest_ledger) = (SELECT store_gen FROM pr_ledger_backup_20261225.pr_ingest_ledger) AND (SELECT generation FROM merger_handoff.pr_ingest_state) = (SELECT generation FROM pr_ledger_backup_20261225.pr_ingest_state))::boolean, false
    UNION ALL SELECT 'C14 other sessions holding or awaiting a lock on a pr_ingest table'::text, 0::text, ((SELECT count(DISTINCT k.pid) FROM pg_locks k JOIN pg_class c ON c.oid = k.relation
   WHERE k.pid <> pg_backend_pid() AND c.relnamespace = 'merger_handoff'::regnamespace AND c.relname LIKE 'pr\_ingest\_%'))::text, ((SELECT count(DISTINCT k.pid) FROM pg_locks k JOIN pg_class c ON c.oid = k.relation
   WHERE k.pid <> pg_backend_pid() AND c.relnamespace = 'merger_handoff'::regnamespace AND c.relname LIKE 'pr\_ingest\_%') = 0)::boolean, false
    UNION ALL SELECT 'Ci gone, filings_backup (information; 51 and 25,124 on 25 Dec)'::text, '-'::text, ((SELECT count(*) FROM merger_handoff.pr_ingest_gone)::text || ', ' || (SELECT count(*) FROM merger_handoff.pr_ingest_path_040_backup)::text)::text, (NULL)::boolean, false
    UNION ALL SELECT 'Cj from_sweep, caught_up_sweep, sweep, complete_sweep (information; 2, 0, 2, 2 on 25 Dec)'::text, '-'::text, ((SELECT from_sweep::text || ', ' || caught_up_sweep::text FROM merger_handoff.pr_ingest_ledger) || ', ' || (SELECT sweep::text || ', ' || complete_sweep::text FROM merger_handoff.pr_ingest_state))::text, (NULL)::boolean, false
    UNION ALL SELECT 'Ck through_at, scan_started (information; 2026-12-20 14:23:13+00 and empty on 25 Dec)'::text, '-'::text, ((SELECT coalesce(through_at::text, 'empty') || ', ' || coalesce(scan_started::text, 'empty') FROM merger_handoff.pr_ingest_state))::text, (NULL)::boolean, false
) r(item, expected, actual, pass, eq)) q;
