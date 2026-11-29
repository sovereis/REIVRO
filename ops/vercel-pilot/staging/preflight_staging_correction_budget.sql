BEGIN ISOLATION LEVEL REPEATABLE READ READ ONLY;
SELECT jsonb_build_object(
    'journal_75',(SELECT count(*)=75 AND min(seq)=1 AND max(seq)=75 FROM reivro_cloud.events),
    'sequence_75_true',(SELECT last_value=75 AND is_called FROM reivro_cloud.events_seq_seq),
    'fixtures_8',(SELECT count(*)=8 FROM reivro_cloud.task_contracts)
        AND (SELECT count(*)=8 FROM reivro_cloud.task_submissions)
        AND (SELECT count(*)=8 FROM reivro_cloud.runs WHERE task_submission_id IS NOT NULL)
        AND (SELECT count(*)=8 FROM reivro_cloud.execution_leases),
    'memberships_4',(SELECT count(*)=4 AND count(*) FILTER (
        WHERE user_id='b84d0929-6a02-493f-9d3c-d201802b2ad2'::uuid)=0 FROM reivro_cloud.memberships),
    'two_revoked_policies',(SELECT count(*)=2 AND bool_and(state='revoked') FROM reivro_cloud.task_policies),
    'corrections_empty',NOT EXISTS(SELECT FROM reivro_cloud.task_corrections)
        AND NOT EXISTS(SELECT FROM reivro_cloud.events WHERE kind='task_authorize_correction'),
    'dispatcher_verified',(SELECT md5(prosrc)='3c56d88c40c4a66f564fa4d51fca0930'
        FROM pg_proc WHERE oid='reivro_cloud.task_dispatch(text,jsonb)'::regprocedure)
);
ROLLBACK;
