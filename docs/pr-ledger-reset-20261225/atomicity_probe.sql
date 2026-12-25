-- atomicity_probe.sql -- NOT RUN. Call 1 of 2. Harmless: it touches nothing in merger_handoff.
-- It answers the one thing nobody could read anywhere: when a statement in the middle of a text fails, does this
-- call undo everything before it? reset.sql and restore.sql rely on that.
-- HOW TO RUN: ONE call of plain "execute SQL", the same call that will carry reset.sql.
-- EXPECTED: the call ENDS WITH AN ERROR, "probe: stopping on purpose". That is the wanted answer. No result set.
-- Then run atomicity_probe_check.sql.
BEGIN;
CREATE SCHEMA pr_ledger_probe_20261225;
CREATE TABLE pr_ledger_probe_20261225.t AS SELECT 1 AS x;
DO $probe$ begin raise exception 'probe: stopping on purpose'; end $probe$;
COMMIT;
SELECT json_build_object('file', 'atomicity_probe.sql', 'all_pass', false, 'failed',
                         json_build_array('the error did not stop the text: do not send reset.sql through this call')) AS result;
