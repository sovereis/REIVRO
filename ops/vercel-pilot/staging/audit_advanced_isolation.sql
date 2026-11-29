BEGIN ISOLATION LEVEL REPEATABLE READ READ ONLY;
WITH roles AS (
    SELECT oid, rolname FROM pg_roles WHERE rolname IN ('anon','authenticated')
), relations AS (
    SELECT c.oid, n.nspname, c.relname, c.relkind, c.relrowsecurity
    FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
    WHERE n.nspname IN ('reivro_cloud','reivro_checks_api')
      AND c.relkind IN ('r','p','v','m','f')
), exposure AS (
    SELECT r.rolname, t.nspname, t.relname
    FROM roles r CROSS JOIN relations t
    WHERE has_table_privilege(r.oid,t.oid,'INSERT,UPDATE,DELETE,TRUNCATE')
       OR has_any_column_privilege(r.oid,t.oid,'INSERT,UPDATE')
)
SELECT jsonb_build_object(
    'journal_75',(SELECT count(*)=75 AND min(seq)=1 AND max(seq)=75 FROM reivro_cloud.events),
    'sequence_75_true',(SELECT last_value=75 AND is_called FROM reivro_cloud.events_seq_seq),
    'membership_baseline',(SELECT count(*)=4 AND count(*) FILTER (
        WHERE user_id='b84d0929-6a02-493f-9d3c-d201802b2ad2'::uuid)=0 FROM reivro_cloud.memberships),
    'fixtures_8',(SELECT count(*)=8 FROM reivro_cloud.task_contracts)
        AND (SELECT count(*)=8 FROM reivro_cloud.task_submissions)
        AND (SELECT count(*)=8 FROM reivro_cloud.runs WHERE task_submission_id IS NOT NULL)
        AND (SELECT count(*)=8 FROM reivro_cloud.execution_leases),
    'two_revoked_policies',(SELECT count(*)=2 AND bool_and(state='revoked') FROM reivro_cloud.task_policies),
    'no_direct_write_grants',NOT EXISTS(SELECT FROM exposure),
    'direct_write_grants',coalesce((SELECT jsonb_agg(to_jsonb(e) ORDER BY rolname,nspname,relname) FROM exposure e),'[]'),
    'cloud_tables_rls',NOT EXISTS(SELECT FROM relations WHERE nspname='reivro_cloud' AND relkind IN ('r','p') AND NOT relrowsecurity),
    'task_rpc_acl',has_function_privilege('authenticated','reivro_checks_api.task_dispatch(text,jsonb)','EXECUTE')
        AND NOT has_function_privilege('anon','reivro_checks_api.task_dispatch(text,jsonb)','EXECUTE')
);
ROLLBACK;
