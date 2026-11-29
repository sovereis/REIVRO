BEGIN ISOLATION LEVEL REPEATABLE READ READ ONLY;
SET LOCAL timezone='UTC';
SELECT encode(sha256(convert_to(jsonb_build_array(
 (SELECT jsonb_agg(to_jsonb(t) ORDER BY (to_jsonb(t)::text COLLATE "C")) FROM reivro_cloud.task_contracts t),
 (SELECT jsonb_agg(to_jsonb(t) ORDER BY (to_jsonb(t)::text COLLATE "C")) FROM reivro_cloud.task_submissions t),
 (SELECT jsonb_agg(to_jsonb(t) ORDER BY (to_jsonb(t)::text COLLATE "C")) FROM reivro_cloud.runs t),
 (SELECT jsonb_agg(to_jsonb(t) ORDER BY (to_jsonb(t)::text COLLATE "C")) FROM reivro_cloud.execution_leases t),
 (SELECT jsonb_agg(to_jsonb(t) ORDER BY (to_jsonb(t)::text COLLATE "C")) FROM reivro_cloud.task_corrections t),
 (SELECT jsonb_agg(to_jsonb(t) ORDER BY seq) FROM reivro_cloud.events t)
)::text,'UTF8')),'hex');
ROLLBACK;
