\set ON_ERROR_STOP on
BEGIN ISOLATION LEVEL REPEATABLE READ READ ONLY;
SET LOCAL timezone='UTC';
WITH project AS (
    SELECT id FROM reivro_cloud.projects WHERE repository_id=8429016789324529
), target_contract AS (
    SELECT * FROM reivro_cloud.task_contracts WHERE id='bd94c740-3494-4da9-8d6f-75e3f50db7ac'
), target_submission AS (
    SELECT * FROM reivro_cloud.task_submissions WHERE id='41baed43-fc2d-4d0b-a210-48157b259bec'
), protected AS (
    SELECT jsonb_build_object(
        'contracts',(SELECT jsonb_agg(to_jsonb(t) ORDER BY project_id,id,version)
                     FROM reivro_cloud.task_contracts t WHERE id NOT IN (SELECT id FROM target_contract)),
        'submissions',(SELECT jsonb_agg(to_jsonb(t) ORDER BY project_id,id)
                       FROM reivro_cloud.task_submissions t WHERE id NOT IN (SELECT id FROM target_submission)),
        'projects',(SELECT jsonb_agg(to_jsonb(t) ORDER BY id) FROM reivro_cloud.projects t),
        'runs',(SELECT jsonb_agg(to_jsonb(t) ORDER BY project_id,id) FROM reivro_cloud.runs t),
        'leases',(SELECT jsonb_agg(to_jsonb(t) ORDER BY to_jsonb(t)) FROM reivro_cloud.execution_leases t),
        'memberships',(SELECT jsonb_agg(to_jsonb(t) ORDER BY project_id,user_id) FROM reivro_cloud.memberships t),
        'policies',(SELECT jsonb_agg(to_jsonb(t) ORDER BY project_id,id) FROM reivro_cloud.task_policies t),
        'corrections',(SELECT jsonb_agg(to_jsonb(t) ORDER BY project_id,submission) FROM reivro_cloud.task_corrections t),
        'events',(SELECT jsonb_agg(to_jsonb(t) ORDER BY seq) FROM reivro_cloud.events t WHERE seq<=90)
    ) AS value
), checks AS (
    SELECT :'checkpoint'::int BETWEEN 90 AND 92
      AND (SELECT count(*)=:'checkpoint'::int AND min(seq)=1 AND max(seq)=:'checkpoint'::int FROM reivro_cloud.events)
      AND (SELECT last_value=:'checkpoint'::int AND is_called FROM reivro_cloud.events_seq_seq)
      AND (SELECT count(*)=9+(:'checkpoint'::int>=91)::int FROM reivro_cloud.task_contracts)
      AND (SELECT count(*)=11+(:'checkpoint'::int=92)::int FROM reivro_cloud.task_submissions)
      AND (SELECT count(*)=11 FROM reivro_cloud.runs WHERE task_submission_id IS NOT NULL)
      AND (SELECT count(*)=11 FROM reivro_cloud.execution_leases)
      AND (SELECT count(*)=4 FROM reivro_cloud.memberships)
      AND (SELECT count(*)=3 FROM reivro_cloud.memberships m JOIN project p ON p.id=m.project_id
          WHERE (m.user_id::text,m.role::text) IN (
              ('18c4dc88-f51b-462e-a87e-c43a494f2a66','reviewer'),
              ('0dae2b29-adaa-48b6-9a96-e9ac646b2a7a','agent'),
              ('70e74944-e39e-4aa2-90ce-a94e8549c2d4','worker')))
      AND (SELECT count(*)=2 AND bool_and(state='revoked') FROM reivro_cloud.task_policies)
      AND (SELECT count(*)=2 AND bool_and(used) FROM reivro_cloud.task_corrections)
      AND (SELECT count(*)=(:'checkpoint'::int>=91)::int FROM target_contract)
      AND (SELECT count(*)=(:'checkpoint'::int=92)::int FROM target_submission)
      AND (:'checkpoint'::int<91 OR EXISTS (
          SELECT FROM target_contract c JOIN reivro_cloud.events e ON (e.project_id,e.subject)=(c.project_id,c.id)
          WHERE c.project_id=(SELECT id FROM project) AND c.version=1
          AND c.digest='03e9791fd1437d534bf795dc8c00739e509693a73d8844fe2dfa7d7596a273d2'
          AND c.document='{"base_sha":"07fc0b907d3aa9659ea7541f80acf6c18586e645","criteria":[{"kind":"exists","path":"guide.md"}]}'
          AND e.seq=91 AND e.kind='task_approve_contract' AND e.actor='18c4dc88-f51b-462e-a87e-c43a494f2a66'))
      AND (:'checkpoint'::int<92 OR EXISTS (
          SELECT FROM target_submission s JOIN reivro_cloud.events e ON (e.project_id,e.subject)=(s.project_id,s.id)
          WHERE s.project_id=(SELECT id FROM project) AND s.version=1
          AND s.contract_id='bd94c740-3494-4da9-8d6f-75e3f50db7ac'
          AND s.digest='03e9791fd1437d534bf795dc8c00739e509693a73d8844fe2dfa7d7596a273d2'
          AND s.head_sha='e0d50dd239f8c8c3c39df84187741009f7496d09'
          AND s.run_id IS NULL AND s.parent IS NULL AND s.result IS NULL
          AND s.actor='0dae2b29-adaa-48b6-9a96-e9ac646b2a7a'
          AND e.seq=92 AND e.kind='task_submit' AND e.actor=s.actor))
      AS ok
)
SELECT coalesce(ok,false) AND (:'checkpoint'::int=90 OR fingerprint=:'baseline_sha256') AS pass,
       fingerprint
FROM checks CROSS JOIN LATERAL (
    SELECT encode(sha256(convert_to(value::text,'UTF8')),'hex') AS fingerprint FROM protected
) x
\gset
\if :pass
\echo TRUST_BOUNDARY_651_CHECKPOINT_PASS journal=:checkpoint /true fingerprint=:fingerprint
\else
\echo TRUST_BOUNDARY_651_CHECKPOINT_FAIL
SELECT 1/0;
\endif
ROLLBACK;
