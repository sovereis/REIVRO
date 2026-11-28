\set ON_ERROR_STOP on
BEGIN ISOLATION LEVEL REPEATABLE READ READ ONLY;
SELECT jsonb_build_object('journal',(SELECT count(*) FROM reivro_cloud.events),'sequence',(SELECT last_value FROM reivro_cloud.events_seq_seq),'policies',(SELECT jsonb_agg(to_jsonb(p)) FROM reivro_cloud.task_policies p WHERE id IN (:'policy1_id'::uuid,:'policy2_id'::uuid)),'submissions',(SELECT jsonb_agg(to_jsonb(s)) FROM reivro_cloud.task_submissions s WHERE id IN (:'source_submission_id'::uuid,:'det_submission_id'::uuid,:'race_submission_id'::uuid)),'events',(SELECT jsonb_agg(jsonb_build_object('seq',seq,'kind',kind,'subject',subject) ORDER BY seq) FROM reivro_cloud.events WHERE seq>55));
COMMIT;
