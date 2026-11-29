\set ON_ERROR_STOP on
BEGIN ISOLATION LEVEL REPEATABLE READ READ ONLY;
WITH p AS (SELECT * FROM reivro_cloud.projects WHERE repository_id=:'repository_id'::bigint),
old AS (SELECT s.id,s.result,r.outcome,r.report,l.state,l.fence,l.attempt_id FROM reivro_cloud.task_submissions s JOIN reivro_cloud.runs r ON (r.project_id,r.id)=(s.project_id,s.run_id) JOIN reivro_cloud.execution_leases l ON (l.project_id,l.run_id)=(r.project_id,r.id) WHERE s.id IN (:'first_submission_id'::uuid,:'second_submission_id'::uuid,:'third_submission_id'::uuid,:'fourth_submission_id'::uuid,:'fifth_submission_id'::uuid)),
contract_doc AS (SELECT jsonb_build_object('base_sha',:'base_sha'::text,'criteria',jsonb_build_array(jsonb_build_object('kind','exists','path','guide.md'))) document),
policy_docs AS (SELECT jsonb_build_object('kind','exists','path','guide.md') p1,jsonb_build_object('kind','protected_path','path','guide.md') p2),
checks AS (SELECT jsonb_build_object(
 'project_unique',(SELECT count(*) FROM p)=1,
 'first_preserved',(SELECT count(*)=1 FROM old WHERE id=:'first_submission_id'::uuid AND state='completed' AND fence=3 AND attempt_id IS NULL AND result->>'status'='VERIFIED' AND outcome='INCONCLUSIVE' AND report=result),
 'second_preserved',(SELECT count(*)=1 FROM old WHERE id=:'second_submission_id'::uuid AND state='terminal' AND fence=3 AND attempt_id IS NULL AND result IS NULL AND outcome='ERROR' AND report IS NULL),
 'third_preserved',(SELECT count(*)=1 FROM old WHERE id=:'third_submission_id'::uuid AND state='running' AND fence=1 AND attempt_id IS NOT NULL AND result IS NULL AND outcome IS NULL AND report IS NULL),
 'fourth_preserved',(SELECT count(*)=1 FROM old WHERE id=:'fourth_submission_id'::uuid AND state='retryable' AND fence=1 AND attempt_id IS NULL AND result IS NULL AND outcome IS NULL AND report IS NULL),
 'fifth_preserved',(SELECT count(*)=1 FROM old WHERE id=:'fifth_submission_id'::uuid AND state='running' AND fence=1 AND attempt_id IS NOT NULL AND result IS NULL AND outcome IS NULL AND report IS NULL),
 'journal_55',(SELECT count(*)=55+:'resume_journal56'::int AND min(seq)=1 AND max(seq)=55+:'resume_journal56'::int FROM reivro_cloud.events),'sequence_55_true',(SELECT last_value=55+:'resume_journal56'::int AND is_called FROM reivro_cloud.events_seq_seq),
 'inventory',(SELECT count(*)=5+:'resume_journal56'::int FROM reivro_cloud.task_contracts) AND (SELECT count(*)=5 FROM reivro_cloud.task_submissions) AND (SELECT count(*)=5 FROM reivro_cloud.runs WHERE task_submission_id IS NOT NULL) AND (SELECT count(*)=5 FROM reivro_cloud.execution_leases),
 'no_policy_or_correction',(SELECT count(*)=0 FROM reivro_cloud.task_policies) AND (SELECT count(*)=0 FROM reivro_cloud.task_corrections),
 'new_ids_absent',NOT EXISTS(SELECT FROM reivro_cloud.task_contracts WHERE (id IN (:'det_contract_id'::uuid,:'race_contract_id'::uuid) OR (:'resume_journal56'::int=0 AND id=:'source_contract_id'::uuid))) AND NOT EXISTS(SELECT FROM reivro_cloud.task_submissions WHERE id IN (:'source_submission_id'::uuid,:'det_submission_id'::uuid,:'race_submission_id'::uuid)) AND NOT EXISTS(SELECT FROM reivro_cloud.task_policies WHERE id IN (:'policy1_id'::uuid,:'policy2_id'::uuid)),
 'recovery_contract', (:'resume_journal56'::int=0 OR EXISTS(
     SELECT 1 FROM reivro_cloud.events e JOIN p ON p.id=e.project_id
     JOIN reivro_cloud.task_contracts c ON (c.project_id,c.id)=(e.project_id,e.subject)
     JOIN reivro_cloud.memberships m ON (m.project_id,m.user_id)=(e.project_id,e.actor)
     CROSS JOIN contract_doc d
     WHERE e.seq=56 AND e.kind='task_approve_contract' AND m.role='reviewer'
       AND c.id=:'source_contract_id'::uuid AND c.version=1 AND c.document=d.document
       AND c.digest=encode(sha256(convert_to(d.document::text,'UTF8')),'hex')
       AND NOT EXISTS(SELECT FROM reivro_cloud.task_submissions s WHERE (s.project_id,s.contract_id)=(c.project_id,c.id)))),
 'no_prepared_xacts',(SELECT count(*)=0 FROM pg_prepared_xacts),
 'dispatch_fingerprints',(SELECT md5(prosrc)='3c56d88c40c4a66f564fa4d51fca0930' FROM pg_proc WHERE oid='reivro_cloud.task_dispatch(text,jsonb)'::regprocedure) AND (SELECT md5(prosrc)='e76a6ec5da5b3a2d9122cbd20e52f9d8' FROM pg_proc WHERE oid='reivro_cloud.execution_dispatch(text,jsonb,uuid)'::regprocedure)
) value)
SELECT jsonb_build_object('checks',value,'all_checks_pass',NOT EXISTS(SELECT FROM jsonb_each(value)e WHERE e.value IS DISTINCT FROM 'true'::jsonb),
'installation_id',(SELECT installation_id FROM p),'repository',(SELECT repository FROM p),'base_ref',(SELECT trusted_base FROM p),
'reviewer_id',(SELECT user_id FROM reivro_cloud.memberships m JOIN p ON p.id=m.project_id WHERE role='reviewer'),'agent_id',(SELECT user_id FROM reivro_cloud.memberships m JOIN p ON p.id=m.project_id WHERE role='agent'),'worker_id',(SELECT user_id FROM reivro_cloud.memberships m JOIN p ON p.id=m.project_id WHERE role='worker'),
'contract_document',(SELECT document FROM contract_doc),'contract_digest',(SELECT encode(sha256(convert_to(document::text,'UTF8')),'hex') FROM contract_doc),
'policy1_document',(SELECT p1 FROM policy_docs),'policy1_digest',(SELECT encode(sha256(convert_to(p1::text,'UTF8')),'hex') FROM policy_docs),
'policy2_document',(SELECT p2 FROM policy_docs),'policy2_digest',(SELECT encode(sha256(convert_to(p2::text,'UTF8')),'hex') FROM policy_docs)) FROM checks;
COMMIT;
