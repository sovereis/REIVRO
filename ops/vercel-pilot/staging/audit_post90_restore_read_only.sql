BEGIN ISOLATION LEVEL REPEATABLE READ READ ONLY;
SET LOCAL statement_timeout='30s';
SET LOCAL lock_timeout='5s';
DO $$
DECLARE obj text; role_name text;
BEGIN
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('reivro_cloud.execution_dispatch(text,jsonb,uuid)')) IS DISTINCT FROM 'e76a6ec5da5b3a2d9122cbd20e52f9d8'
 OR (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('reivro_cloud.dispatch(text,jsonb)')) IS DISTINCT FROM '5789d2beb5926fbfe2006973dd66d337'
 OR (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('reivro_cloud.task_dispatch(text,jsonb)')) IS DISTINCT FROM '3c56d88c40c4a66f564fa4d51fca0930'
 OR (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('reivro_cloud.dispatch_v1(text,jsonb)')) IS DISTINCT FROM '7b65dd994ca180ed06312d3c0a7820fe'
 OR (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('reivro_checks_api.dispatch(text,jsonb)')) IS DISTINCT FROM '33ebec2c2d3ac3c64b6955369778fc61'
 OR (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('reivro_checks_api.read_run(bigint,uuid)')) IS DISTINCT FROM '8815aa0cb0ee1f7b6c1d64315bd019d1'
 OR (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('reivro_checks_api.task_dispatch(text,jsonb)')) IS DISTINCT FROM '3458700a52910337fea6aca7f57d8f03'
 THEN RAISE EXCEPTION '003 function fingerprint mismatch'; END IF;
 IF EXISTS(SELECT FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
  WHERE ((n.nspname='reivro_cloud' AND p.proname IN ('execution_dispatch','dispatch','task_dispatch','dispatch_v1'))
   OR (n.nspname='reivro_checks_api' AND p.proname IN ('dispatch','task_dispatch','read_run')))
  AND (pg_get_userbyid(p.proowner)<>'postgres'
   OR p.prosecdef IS DISTINCT FROM (n.nspname='reivro_cloud')
   OR p.proconfig IS DISTINCT FROM ARRAY['search_path='||chr(34)||chr(34)])) THEN
  RAISE EXCEPTION 'Unexpected function owner/security/search_path'; END IF;
 FOREACH obj IN ARRAY ARRAY['task_contracts','task_submissions','task_policies','task_corrections','execution_leases'] LOOP
  IF NOT coalesce((SELECT relrowsecurity FROM pg_class WHERE oid=to_regclass('reivro_cloud.'||obj)),false) THEN RAISE EXCEPTION 'Private table RLS missing'; END IF;
  FOREACH role_name IN ARRAY ARRAY['anon','authenticated','service_role'] LOOP
   IF has_table_privilege(role_name,'reivro_cloud.'||obj,'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER') THEN RAISE EXCEPTION 'Private table exposed'; END IF;
  END LOOP;
 END LOOP;
 FOREACH role_name IN ARRAY ARRAY['anon','authenticated','service_role'] LOOP
  IF has_function_privilege(role_name,'reivro_cloud.execution_dispatch(text,jsonb,uuid)','EXECUTE')
   OR has_function_privilege(role_name,'reivro_cloud.dispatch_v1(text,jsonb)','EXECUTE') THEN RAISE EXCEPTION 'Private function exposed'; END IF;
 END LOOP;
 IF NOT has_function_privilege('authenticated','reivro_checks_api.task_dispatch(text,jsonb)','EXECUTE')
 OR NOT has_function_privilege('authenticated','reivro_cloud.task_dispatch(text,jsonb)','EXECUTE')
 OR has_function_privilege('anon','reivro_checks_api.task_dispatch(text,jsonb)','EXECUTE')
 OR has_function_privilege('service_role','reivro_checks_api.task_dispatch(text,jsonb)','EXECUTE')
 OR has_function_privilege('anon','reivro_cloud.task_dispatch(text,jsonb)','EXECUTE')
 OR has_function_privilege('service_role','reivro_cloud.task_dispatch(text,jsonb)','EXECUTE')
 OR EXISTS(SELECT FROM pg_constraint k JOIN pg_namespace n ON n.oid=k.connamespace WHERE n.nspname='reivro_cloud' AND NOT k.convalidated)
 OR to_regclass('reivro_cloud.one_active_guard') IS NULL THEN RAISE EXCEPTION '003 privilege/history mismatch'; END IF;
 FOREACH obj IN ARRAY ARRAY['syntax_delivery','syntax_revision','task_execution'] LOOP
  IF NOT EXISTS(SELECT FROM pg_index WHERE indexrelid=to_regclass('reivro_cloud.'||obj) AND indisunique AND indisvalid AND indpred IS NOT NULL)
  THEN RAISE EXCEPTION 'Execution index missing or invalid'; END IF;
 END LOOP;
 IF NOT EXISTS(SELECT FROM pg_constraint WHERE conrelid='reivro_cloud.runs'::regclass AND contype='f'
  AND confrelid='reivro_cloud.task_submissions'::regclass) THEN RAISE EXCEPTION 'Task run identity FK missing'; END IF;
END $$;
DO $$
BEGIN
 IF (SELECT count(*) FROM supabase_migrations.schema_migrations) <> 3
 OR NOT EXISTS (SELECT FROM supabase_migrations.schema_migrations WHERE version='20261123210041' AND name='reivro_firewall_staging')
 OR EXISTS (
 SELECT FROM (VALUES
 ('20261126000200','reivro_durable_execution_002','2ea6824530ffed52a33f6ac449f0b396f19b24d511eef092fc713bea10c39fb4'),
 ('20261126000300','reivro_control_plane_003','6ffe1673191eac4335c3798daf9d3c34cb01551f9f674dd9ebdfa31215c88c19')
 ) AS e(version,name,sha)
 WHERE NOT EXISTS (SELECT FROM supabase_migrations.schema_migrations m
 WHERE m.version=e.version AND m.name=e.name AND cardinality(m.statements)=1
 AND m.idempotency_key='reivro:'||e.version||':'||e.sha
 AND encode(sha256(convert_to(m.statements[1],'UTF8')),'hex')=e.sha))
 THEN RAISE EXCEPTION 'Unexpected migration ledger'; END IF;
END $$;
SET LOCAL timezone='UTC';
DO $baseline$
DECLARE preserved text;
BEGIN
WITH params AS (
    SELECT 'ea2dde97-b45f-478a-8f46-6d0df98f45dd'::uuid AS id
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
SELECT encode(sha256(convert_to(value::text,'UTF8')),'hex') INTO STRICT preserved FROM protected;
 IF preserved IS DISTINCT FROM '7977d0bd3c128146464e9aab256e9f2eceb2d2b3f472aca925aa873210032035'
 OR (SELECT row(count(*),min(seq),max(seq)) FROM reivro_cloud.events) IS DISTINCT FROM ROW(90::bigint,1::bigint,90::bigint)
 OR NOT EXISTS(SELECT FROM reivro_cloud.events_seq_seq WHERE last_value=90 AND is_called)
 OR (SELECT count(*) FROM reivro_cloud.task_contracts)<>9
 OR (SELECT count(*) FROM reivro_cloud.task_submissions)<>11
 OR (SELECT count(*) FROM reivro_cloud.runs WHERE task_submission_id IS NOT NULL)<>11
 OR (SELECT count(*) FROM reivro_cloud.execution_leases)<>11
 OR (SELECT count(*) FROM reivro_cloud.task_corrections)<>2
 OR EXISTS(SELECT FROM reivro_cloud.task_corrections c WHERE NOT c.used OR
     (SELECT count(*) FROM reivro_cloud.task_submissions s WHERE (s.project_id,s.parent)=(c.project_id,c.submission))<>1)
 OR (SELECT count(*) FROM auth.users)<>6
 THEN RAISE EXCEPTION 'Journal 90 recovery baseline differs'; END IF;
END $baseline$;
SELECT 'POST90_CLOUD_AUTH_BASELINE_PASS' AS status;
ROLLBACK;
