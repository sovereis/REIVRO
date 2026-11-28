\set ON_ERROR_STOP on
BEGIN ISOLATION LEVEL REPEATABLE READ READ ONLY;
WITH checks AS (SELECT jsonb_build_object(
 'journal',(SELECT count(*)=:'expected_events'::int AND max(seq)=:'expected_events'::int FROM reivro_cloud.events),
 'sequence',(SELECT last_value=:'expected_events'::int AND is_called FROM reivro_cloud.events_seq_seq),
 'contracts',(SELECT count(*)=:'expected_inventory'::int FROM reivro_cloud.task_contracts),
 'submissions',(SELECT count(*)=:'expected_inventory'::int FROM reivro_cloud.task_submissions),
 'runs',(SELECT count(*)=:'expected_inventory'::int FROM reivro_cloud.runs WHERE task_submission_id IS NOT NULL),
 'leases',(SELECT count(*)=:'expected_inventory'::int FROM reivro_cloud.execution_leases),
 'policy1',CASE WHEN :'expected_policy1'='absent' THEN NOT EXISTS(SELECT FROM reivro_cloud.task_policies WHERE id=:'policy1_id'::uuid) ELSE EXISTS(SELECT FROM reivro_cloud.task_policies WHERE id=:'policy1_id'::uuid AND state=:'expected_policy1') END,
 'policy2',CASE WHEN :'expected_policy2'='absent' THEN NOT EXISTS(SELECT FROM reivro_cloud.task_policies WHERE id=:'policy2_id'::uuid) ELSE EXISTS(SELECT FROM reivro_cloud.task_policies WHERE id=:'policy2_id'::uuid AND state=:'expected_policy2') END,
 'no_prepared_xacts',(SELECT count(*)=0 FROM pg_prepared_xacts)
) value)
SELECT jsonb_build_object('checks',value,'all_checks_pass',NOT EXISTS(SELECT FROM jsonb_each(value)e WHERE e.value IS DISTINCT FROM 'true'::jsonb),'journal',(SELECT count(*) FROM reivro_cloud.events)) FROM checks;
COMMIT;
