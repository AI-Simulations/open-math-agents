-- atomicity_probe_check.sql -- NOT RUN. Call 2 of 2. Read only: one SELECT, one JSON value.
-- all_pass = true : the probe's schema is gone, so an error undoes the whole text: go on.
-- all_pass = false: the call commits statement by statement. STOP: reset.sql must not go through it. Clean up with
--   DROP SCHEMA pr_ledger_probe_20261225 CASCADE;   (only the probe's own one-row table is inside)
-- If this call answers "current transaction is aborted", send ROLLBACK; once and run it again.
SELECT json_build_object('file', 'atomicity_probe_check.sql',
                         'all_pass', to_regnamespace('pr_ledger_probe_20261225') IS NULL,
                         'failed', CASE WHEN to_regnamespace('pr_ledger_probe_20261225') IS NULL THEN '[]'::json
                                        ELSE json_build_array('P1 the probe''s schema is undone') END,
                         'lines', json_build_array(json_build_object('item', 'P1 the probe''s schema is undone',
                             'expected', 'true', 'actual', (to_regnamespace('pr_ledger_probe_20261225') IS NULL)::text,
                             'pass', to_regnamespace('pr_ledger_probe_20261225') IS NULL))) AS result;
