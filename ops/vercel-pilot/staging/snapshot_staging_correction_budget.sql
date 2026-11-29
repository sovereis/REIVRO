BEGIN ISOLATION LEVEL REPEATABLE READ READ ONLY;
WITH params AS (
    SELECT :'contract_id'::uuid AS id
), project AS (
    SELECT * FROM reivro_cloud.projects WHERE repository_id=8429016789324529
), fresh AS (
    SELECT s.* FROM reivro_cloud.task_submissions s JOIN project p ON s.project_id=p.id
    WHERE s.contract_id=(SELECT id FROM params)
), doc AS (
    SELECT jsonb_build_object('base_sha',substr(encode(sha256(convert_to(id::text,'UTF8')),'hex'),1,40),
        'criteria',jsonb_build_array(jsonb_build_object('kind','exists','path','guide.md'))) AS document FROM params
), protected AS (
    SELECT jsonb_build_array(
        (SELECT jsonb_agg(to_jsonb(t) ORDER BY to_jsonb(t)) FROM reivro_cloud.task_contracts t WHERE id<>(SELECT id FROM params)),
        (SELECT jsonb_agg(to_jsonb(t) ORDER BY to_jsonb(t)) FROM reivro_cloud.task_submissions t WHERE NOT EXISTS(SELECT 1 FROM fresh f WHERE (f.project_id,f.id)=(t.project_id,t.id))),
        (SELECT jsonb_agg(to_jsonb(t) ORDER BY to_jsonb(t)) FROM reivro_cloud.runs t WHERE NOT EXISTS(SELECT 1 FROM fresh f WHERE (f.project_id,f.run_id)=(t.project_id,t.id))),
        (SELECT jsonb_agg(to_jsonb(t) ORDER BY to_jsonb(t)) FROM reivro_cloud.execution_leases t WHERE NOT EXISTS(SELECT 1 FROM fresh f WHERE (f.project_id,f.run_id)=(t.project_id,t.run_id))),
        (SELECT jsonb_agg(to_jsonb(t) ORDER BY to_jsonb(t)) FROM reivro_cloud.memberships t),
        (SELECT jsonb_agg(to_jsonb(t) ORDER BY to_jsonb(t)) FROM reivro_cloud.task_policies t),
        (SELECT jsonb_agg(to_jsonb(t) ORDER BY seq) FROM reivro_cloud.events t WHERE seq<=75)
    ) AS value
)
SELECT jsonb_build_object(
    'journal',(SELECT count(*) FROM reivro_cloud.events),
    'sequence',(SELECT last_value FROM reivro_cloud.events_seq_seq),
    'is_called',(SELECT is_called FROM reivro_cloud.events_seq_seq),
    'protected_hash',(SELECT encode(sha256(convert_to(value::text,'UTF8')),'hex') FROM protected),
    'contracts',(SELECT count(*) FROM reivro_cloud.task_contracts),
    'submissions',(SELECT count(*) FROM reivro_cloud.task_submissions),
    'runs',(SELECT count(*) FROM reivro_cloud.runs WHERE task_submission_id IS NOT NULL),
    'leases',(SELECT count(*) FROM reivro_cloud.execution_leases),
    'corrections',(SELECT count(*) FROM reivro_cloud.task_corrections),
    'used_corrections',(SELECT count(*) FROM reivro_cloud.task_corrections c JOIN fresh f ON (f.project_id,f.id)=(c.project_id,c.submission)
        WHERE c.used AND EXISTS(SELECT 1 FROM fresh child WHERE child.parent=f.id)),
    'completed',(SELECT count(*) FROM fresh f JOIN reivro_cloud.runs r ON (r.project_id,r.id)=(f.project_id,f.run_id)
        JOIN reivro_cloud.execution_leases l ON (l.project_id,l.run_id)=(r.project_id,r.id)
        WHERE f.result->>'status'='INCOMPLETE' AND r.report=f.result AND r.outcome='INCONCLUSIVE'
        AND l.state='completed' AND l.fence=1 AND l.attempt_id IS NULL),
    'events',coalesce((SELECT jsonb_agg(concat_ws('|',kind,actor,subject) ORDER BY seq) FROM reivro_cloud.events WHERE seq>75),'[]'::jsonb),
    'installation_id',(SELECT installation_id FROM project),
    'repository',(SELECT repository FROM project),
    'base_ref',(SELECT trusted_base FROM project),
    'base_sha',(SELECT document->>'base_sha' FROM doc),
    'document',(SELECT document FROM doc),
    'digest',(SELECT encode(sha256(convert_to(document::text,'UTF8')),'hex') FROM doc)
);
ROLLBACK;
