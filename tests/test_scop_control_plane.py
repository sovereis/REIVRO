"""Real disposable PostgreSQL; Auth claims here are synthetic, never hosted JWTs."""
from concurrent.futures import ThreadPoolExecutor
from hashlib import sha256
import os
import subprocess
from threading import Barrier
import json
from uuid import uuid4

import pytest
from test_scop_firewall_checks import pg, WORKER, REVIEWER, OTHER
from server import scop_task_policy as task_policy
from server.scop_task_cloud_verify import build_result, policy_path
from server.scop_task_verification import GitObjects


def call(pg, who, action, data, valid=True):
    payload = json.dumps(data).replace("'", "''")
    raw = pg(f"begin; set local role authenticated; set local request.jwt.claim.sub='{who}'; "
             f"select reivro_checks_api.task_dispatch('{action}','{payload}'::jsonb); commit;", valid=valid)
    return json.loads(raw) if valid else raw


@pytest.fixture
def case(pg):
    agent, viewer, absent = [str(uuid4()) for _ in range(3)]
    for user, role in ((agent, 'agent'), (viewer, 'viewer'), (absent, None)):
        pg(f"insert into auth.users(id) values('{user}');")
        if role:
            pg(f"insert into reivro_cloud.memberships values('10000000-0000-0000-0000-000000000001','{user}','{role}');")
    identifier = str(uuid4())
    document = {'base_sha': 'a'*40, 'criteria': [{'kind':'exists','path':'guide.md'}]}
    encoded = json.dumps(document)
    digest = pg(f"select encode(sha256(convert_to('{encoded}'::jsonb::text,'UTF8')),'hex');")
    contract = {'repository_id':101, 'id':identifier,'version':1,'digest':digest,'document':document}
    call(pg, REVIEWER, 'approve_contract', contract)
    submission = {'repository_id':101,'id':str(uuid4()),'version':1,'contract_id':identifier,'digest':digest,'head_sha':'b'*40}
    return agent,viewer,absent,contract,submission


def claim(pg, data):
    request = {**data, 'repository':'example/fixture','base_ref':'main','installation_id':201,
               'delivery':str(uuid4()),'pr':int(uuid4().hex[:6],16)+10000,
               'base_sha':'a'*40,'verifier':'task-completion-v1'}
    return request, call(pg,WORKER,'claim',request)


def finish(pg, request, lease, status='INCOMPLETE', valid=True):
    result = {k:request[k] for k in ('digest','base_sha','head_sha','verifier')}
    return call(pg,WORKER,'finish',{**request,**lease,'id':request['id'],
                                  'result':{**result,'status':status,'evidence':{'digest':'c'*64},'policy_set':lease.get('policy_set',call(pg,REVIEWER,'read',request)['policy_set'])}}, valid)


def test_roles_direct_writes_and_replay(pg,case):
    agent,viewer,absent,contract,data=case
    for user in (agent,WORKER,viewer,absent,OTHER):
        for action in ('approve_contract','approve_policy','revoke_policy','confirm','authorize_correction'):
            assert 'Denied' in call(pg,user,action,contract,False)
    for user in (viewer,absent,OTHER,REVIEWER,WORKER):
        assert 'Denied' in call(pg,user,'submit',data,False)
    assert call(pg,agent,'submit',data)['id']==data['id']
    assert call(pg,agent,'submit',data)['state']=='duplicate'
    assert 'conflict' in call(pg,agent,'submit',{**data,'head_sha':'c'*40},False)
    assert 'Denied' in call(pg,agent,'finish',data,False)
    assert 'Denied' in call(pg,absent,'read',data,False)
    assert call(pg,viewer,'read',data)['head_sha']==data['head_sha']
    for table in ('task_contracts','task_submissions','task_policies','task_corrections'):
        assert 'permission denied' in pg(f"set role authenticated; delete from reivro_cloud.{table};",valid=False)
    assert 'permission denied' in pg("set role authenticated; update reivro_cloud.task_contracts set document='{}'::jsonb;",valid=False)
    assert 'duplicate key' in call(pg,REVIEWER,'approve_contract',contract,False)
    pg(f"delete from reivro_cloud.memberships where user_id='{agent}';")
    assert 'Denied' in call(pg,agent,'read',data,False)


def test_core_consolidation(pg, tmp_path):
    """Integration rehearsal: real Git and SQL, synthetic approvals and roles."""
    env = {"PATH": os.defpath, "GIT_CONFIG_NOSYSTEM": "1", "GIT_CONFIG_GLOBAL": "/dev/null",
           "GIT_AUTHOR_NAME": "Local test", "GIT_AUTHOR_EMAIL": "test@example.invalid",
           "GIT_COMMITTER_NAME": "Local test", "GIT_COMMITTER_EMAIL": "test@example.invalid"}

    def git(*args):
        return subprocess.check_output(
            ["/usr/bin/git", "-c", "core.hooksPath=/dev/null", "-C", str(tmp_path), *args],
            env=env, text=True, timeout=5).strip()

    def commit(message):
        git("add", "--", ".")
        git("commit", "-qm", message)
        return objects.head()

    def digest(document):
        literal = json.dumps(document).replace("'", "''")
        return pg(f"select encode(sha256(convert_to('{literal}'::jsonb::text,'UTF8')),'hex');")

    agent = str(uuid4())
    pg(f"insert into auth.users values('{agent}'); "
       f"insert into reivro_cloud.memberships values('10000000-0000-0000-0000-000000000001','{agent}','agent');")
    git("init", "-q", "--template=", "--object-format=sha1")
    objects = GitObjects(tmp_path)
    source = tmp_path / "summary.py"
    source.write_text("def total(values):\n    return sum(values)\n")
    base = commit("Initialize disposable repository")

    def verify_revision(base_sha, criterion, source_code, pr):
        task_id, event_id = str(uuid4()), str(uuid4())
        contract = {"version": 1, "project": "example/fixture", "task_id": task_id,
                    "base_sha": base_sha, "objective": "Verify independently approved Git criteria.",
                    "allowed_paths": ["guide.md", "summary.py"], "protected_paths": [],
                    "criteria": [criterion]}
        scope = {"repository_id": 101}
        pinned = digest(contract)
        call(pg, REVIEWER, "approve_contract", {**scope, "id": task_id, "version": 1,
                                                "document": contract, "digest": pinned})
        source.write_text(source_code)
        head = commit(f"Change summary implementation {pr}")
        submission = {"version": 1, "agent": "codex", "project": "example/fixture",
                      "task_id": task_id, "event_id": event_id, "head_sha": head, "pr": pr}
        request = {**scope, "id": event_id, "contract_id": task_id, "version": 1,
                   "digest": pinned, "head_sha": head}
        call(pg, agent, "submit", request)
        work = {**request, "installation_id": 201, "repository": "example/fixture",
                "base_ref": "main", "base_sha": base_sha, "pr": pr,
                "verifier": "task-completion-v1", "delivery": event_id}
        lease = call(pg, WORKER, "claim", work)
        with pytest.raises(ValueError, match="do not match"):
            build_result(lease, {**submission, "head_sha": base_sha}, objects)
        if lease["policy_set"]:
            damaged = [{**entry, "digest": "0" * 64} for entry in lease["policy_set"]]
            with pytest.raises(ValueError, match="Policy digest mismatch"):
                build_result({**lease, "policy_set": damaged}, submission, objects)
            original_blob = objects.blob
            try:
                objects.blob = lambda commit_sha, path, **options: (
                    False if path == policy_path(lease["policy_set"][0]["id"])
                    else original_blob(commit_sha, path, **options))
                with pytest.raises(ValueError, match="artifact unavailable at BASE"):
                    build_result(lease, submission, objects)
            finally:
                objects.blob = original_blob
        result = build_result(lease, submission, objects)
        call(pg, WORKER, "finish", {**work, **{key: lease[key] for key in ("run_id", "attempt_id", "fence")},
                                   "result": result})
        persisted = call(pg, REVIEWER, "read", request)["result"]
        assert persisted == result
        return event_id, head, contract, persisted

    first, first_head, contract, observed = verify_revision(
        base, {"kind": "exists", "path": "guide.md"},
        "def total(values):\n    return sum(values, 0)\n", 1)
    assert observed["status"] == "INCOMPLETE"
    predicate, paths = task_policy.from_failure(contract, observed["evidence"]["assessment"], criterion_index=0)
    source_keys = [task_policy.failure_key(contract["project"], predicate, path) for path in paths]
    policy = str(uuid4())
    approval = {"repository_id": 101, "id": policy, "source": first,
                "document": predicate, "digest": digest(predicate)}
    assert "Denied" in call(pg, agent, "confirm", {"repository_id": 101, "id": first}, False)
    assert "Denied" in call(pg, agent, "approve_policy", approval, False)
    assert "Denied" in call(pg, WORKER, "approve_policy", approval, False)
    call(pg, REVIEWER, "confirm", {"repository_id": 101, "id": first})
    call(pg, REVIEWER, "approve_policy", approval)

    # Version the approved predicate bytes, as stored by PostgreSQL.
    manifest = pg(f"select document::text from reivro_cloud.task_policies where id='{policy}';")
    assert sha256(manifest.encode("ascii")).hexdigest() == approval["digest"]
    path = policy_path(policy)
    (tmp_path / path).parent.mkdir(parents=True)
    (tmp_path / path).write_bytes(manifest.encode("ascii"))
    approved_base = commit("Version the approved policy")
    assert objects.blob(approved_base, path, digest=True) == approval["digest"]
    second, second_head, _, repeated = verify_revision(
        approved_base, {"kind": "exists", "path": "summary.py"},
        "def total(values):\n    return sum(value for value in values)\n", 2)
    assert first != second and first_head != second_head
    assert repeated["evidence"]["assessment"]["status"] == "VERIFIED"
    assert repeated["status"] == "POLICY_VIOLATION"
    assert repeated["evidence"]["violated_policies"] == [{"id": policy, "failure_keys": source_keys}]
    assert pg(f"select source from reivro_cloud.task_policies where id='{policy}';") == first
    assert pg(f"select actor from reivro_cloud.events where kind='task_approve_policy' and subject='{policy}';") == REVIEWER
    print(f"LOCAL_REHEARSAL first={first_head} second={second_head} policy_commit={approved_base} "
          f"policy_sha256={approval['digest']} first_evidence={observed['evidence']['digest']} "
          f"second_evidence={repeated['evidence']['digest']}")


def test_trust_boundary(pg, case):
    agent, _, _, contract, data = case
    call(pg, agent, 'submit', data)
    request, lease = claim(pg, data)
    assert finish(pg, request, lease)['result']['status'] == 'INCOMPLETE'
    before = pg('select count(*) from reivro_cloud.events;')
    for principal in (agent, WORKER):
        for action in ('approve_contract', 'approve_policy', 'authorize_correction'):
            assert 'Denied task role' in call(pg, principal, action, data, False)
        assert 'Denied' in pg(f"""
            begin;
            set local role authenticated;
            set local request.jwt.claim.sub='{principal}';
            select reivro_checks_api.dispatch('approve','{{"repository_id":101,"id":"{contract['id']}"}}');
            commit;
        """, valid=False)
    assert pg('select count(*) from reivro_cloud.events;') == before
    call(pg, REVIEWER, 'authorize_correction', data)
    assert pg(f"select actor from reivro_cloud.events where subject='{data['id']}' "
              "and kind='task_authorize_correction';") == REVIEWER


def test_correction_budget(pg, case):
    agent, _, _, _, root = case

    def incomplete(data):
        request, lease = claim(pg, data)
        assert finish(pg, request, lease)['result']['status'] == 'INCOMPLETE'

    def child(parent, head):
        return {**parent, 'parent': parent['id'], 'id': str(uuid4()), 'head_sha': head * 40}

    call(pg, agent, 'submit', root)
    incomplete(root)
    assert 'Denied task role' in call(pg, agent, 'authorize_correction', root, False)
    assert 'not authorized' in call(pg, agent, 'submit', child(root, 'c'), False)
    assert 'ERROR:' in call(pg, OTHER, 'authorize_correction', {**root, 'repository_id': 102}, False)
    assert call(pg, REVIEWER, 'authorize_correction', root)['id'] == root['id']
    assert 'duplicate key' in call(pg, REVIEWER, 'authorize_correction', root, False)

    candidates = [child(root, 'c'), child(root, 'd')]
    barrier = Barrier(2, timeout=5)

    def compete(data):
        payload = json.dumps(data)
        barrier.wait()
        raw = pg(f"""
            begin;
            set local role authenticated;
            set local request.jwt.claim.sub='{agent}';
            do $test$ begin
              perform reivro_checks_api.task_dispatch('submit','{payload}'::jsonb);
            exception when insufficient_privilege then
              if sqlerrm <> 'Correction not authorized' then raise; end if;
            end $test$;
            commit;
        """)
        assert raw == ''

    with ThreadPoolExecutor(max_workers=2) as pool:
        list(pool.map(compete, candidates))
    winner = pg(f"select id from reivro_cloud.task_submissions where parent='{root['id']}';")
    assert winner in {data['id'] for data in candidates}
    first = next(data for data in candidates if data['id'] == winner)
    assert call(pg, agent, 'submit', first)['state'] == 'duplicate'
    assert 'not authorized' in call(pg, agent, 'submit', child(root, 'e'), False)
    assert 'duplicate key' in call(pg, REVIEWER, 'authorize_correction', root, False)

    incomplete(first)
    assert call(pg, REVIEWER, 'authorize_correction', first)['id'] == first['id']
    second = child(first, 'f')
    assert call(pg, agent, 'submit', second)['id'] == second['id']
    incomplete(second)
    assert 'Correction budget exhausted' in call(pg, REVIEWER, 'authorize_correction', second, False)

    ids = ','.join(f"'{data['id']}'::uuid" for data in (root, first, second))
    assert pg(f"select count(*) from reivro_cloud.task_corrections "
              f"where submission in ({ids}) and used;") == '2'
    assert pg(f"select count(*) from reivro_cloud.task_corrections where submission in ({ids});") == '2'
    for kind, actor, subjects in (
        ('task_authorize_correction', REVIEWER, (root, first)),
        ('task_submit', agent, (root, first, second)),
    ):
        events = pg(f"select actor,subject from reivro_cloud.events "
                    f"where kind='{kind}' and subject in ({ids}) order by seq;")
        assert events.splitlines() == [f"{actor}|{data['id']}" for data in subjects]


def test_advanced_isolation(pg, case):
    agent, _, second_agent, contract, data = case
    pg(f"insert into reivro_cloud.memberships values"
       f"('10000000-0000-0000-0000-000000000001','{second_agent}','agent'),"
       f"('10000000-0000-0000-0000-000000000002','{second_agent}','agent');")
    call(pg, agent, 'submit', data)
    request, lease = claim(pg, data)

    def snapshot():
        tables = ('task_contracts', 'task_submissions', 'runs', 'execution_leases',
                  'task_policies', 'task_corrections', 'events', 'memberships')
        return tuple(pg(f"select coalesce(jsonb_agg(j order by j)::text,'[]') "
                        f"from (select to_jsonb(t) j from reivro_cloud.{table} t) q;")
                     for table in tables)

    before = snapshot()
    for action in ('confirm', 'approve_policy', 'authorize_correction'):
        payload = {**data, 'repository_id': 102, 'source': data['id']}
        assert 'ERROR:' in call(pg, OTHER, action, payload, False)
    assert 'Denied submission owner' in call(pg, second_agent, 'submit', data, False)
    assert 'no rows' in call(pg, second_agent, 'submit', {**data, 'repository_id': 102}, False)
    assert 'identity mismatch' in call(pg, WORKER, 'claim', {**request, 'digest': '0'*64}, False)
    for field, value in (('head_sha', 'e'*40), ('base_sha', 'f'*40), ('digest', '0'*64)):
        assert 'Invalid authoritative result' in finish(pg, {**request, field: value}, lease, valid=False)
    assert 'Invalid contract' in call(pg, REVIEWER, 'approve_contract',
                                      {**contract, 'id': str(uuid4()), 'digest': '0'*64}, False)
    assert snapshot() == before
    assert pg("""
        select count(*) from pg_class c join pg_namespace n on n.oid=c.relnamespace
        cross join pg_roles r
        where n.nspname in ('reivro_cloud','reivro_checks_api')
          and c.relkind in ('r','p','v','m','f')
          and r.rolname in ('anon','authenticated')
          and (has_table_privilege(r.oid,c.oid,'INSERT,UPDATE,DELETE,TRUNCATE')
               or has_any_column_privilege(r.oid,c.oid,'INSERT,UPDATE'));
    """) == '0'


def test_leases_head_binding_crash_and_recovery(pg,case):
    agent,_,_,_,data=case
    call(pg,agent,'submit',data)
    request,lease=claim(pg,data)
    assert lease['state']=='running'
    assert 'identity mismatch' in call(pg,WORKER,'claim',{**request,'head_sha':'d'*40},False)
    pg(f"update reivro_cloud.execution_leases set lease_until=clock_timestamp()-interval '1 second' where run_id='{lease['run_id']}';")
    assert 'lease lost' in finish(pg,request,lease,valid=False)
    fresh=call(pg,WORKER,'claim',request)
    assert fresh['fence']==2
    assert 'lease lost' in finish(pg,request,lease,valid=False)
    assert finish(pg,request,fresh)['result']['status']=='INCOMPLETE'
    assert call(pg,WORKER,'claim',request)['state']=='completed'
    assert call(pg,REVIEWER,'read',data)['result']['status']=='INCOMPLETE'
    call(pg,REVIEWER,'confirm',data)
    assert 'duplicate key' in call(pg,agent,'submit',{**data,'id':str(uuid4()),'head_sha':'d'*40},False)
    call(pg,REVIEWER,'authorize_correction',data)
    corrected={**data,'id':str(uuid4()),'head_sha':'c'*40,'parent':data['id']}
    call(pg,agent,'submit',corrected)
    assert call(pg,agent,'submit',corrected)['state']=='duplicate'
    assert 'not authorized' in call(pg,agent,'submit',{**corrected,'id':str(uuid4())},False)


def test_policy_sets_revocation_and_concurrent_submit(pg,case):
    agent,_,_,_,data=case
    with ThreadPoolExecutor(2) as pool:
        results=list(pool.map(lambda _:call(pg,agent,'submit',data),range(2)))
    assert sum(r.get('state')=='duplicate' for r in results)==1
    request,lease=claim(pg,data)
    finish(pg,request,lease)
    call(pg,REVIEWER,'confirm',data)
    policies=[]
    for path in ('guide.md','other.md'):
        doc={'kind':'exists','path':path}
        digest=pg(f"select encode(sha256(convert_to('{json.dumps(doc)}'::jsonb::text,'UTF8')),'hex');")
        policy={**data,'id':str(uuid4()),'source':data['id'],'document':doc,'digest':digest}
        call(pg,REVIEWER,'approve_policy',policy);policies.append(policy)
    call(pg,REVIEWER,'authorize_correction',data)
    next_data={**data,'id':str(uuid4()),'head_sha':'e'*40,'parent':data['id']}
    call(pg,agent,'submit',next_data)
    request,lease=claim(pg,next_data)
    assert len(call(pg,REVIEWER,'read',next_data)['policy_set'])>=2
    call(pg,REVIEWER,'revoke_policy',policies[0])
    assert finish(pg,request,lease,'VERIFIED')['result']['status']=='INCONCLUSIVE'
    assert pg(f"select state from reivro_cloud.task_policies where id='{policies[0]['id']}';")=='revoked'


def test_revoked_worker_and_invalid_result(pg,case):
    agent,_,_,_,data=case
    call(pg,agent,'submit',data)
    request,lease=claim(pg,data)
    bad={**request,**lease,'id':data['id'],'result':{'status':'VERIFIED','evidence':{}}}
    assert 'Invalid authoritative result' in call(pg,WORKER,'finish',bad,False)
    pg(f"delete from reivro_cloud.memberships where project_id='10000000-0000-0000-0000-000000000001' and user_id='{WORKER}';")
    try:
        assert 'Denied' in finish(pg,request,lease,valid=False)
    finally:
        pg(f"insert into reivro_cloud.memberships values('10000000-0000-0000-0000-000000000001','{WORKER}','worker');")


def test_restore_preserves_control_decisions(pg,case):
    import os
    import subprocess
    agent,_,_,contract,data=case
    call(pg,agent,'submit',data)
    request,lease=claim(pg,data)
    finish(pg,request,lease)
    call(pg,REVIEWER,'confirm',data)
    policy_document={'kind':'exists','path':'guide.md'}
    policy_digest=pg(f"select encode(sha256(convert_to('{json.dumps(policy_document)}'::jsonb::text,'UTF8')),'hex');")
    policy={**data,'id':str(uuid4()),'source':data['id'],'document':policy_document,'digest':policy_digest}
    call(pg,REVIEWER,'approve_policy',policy)
    call(pg,REVIEWER,'revoke_policy',policy)
    container=os.environ['REIVRO_LOCAL_TEST_POSTGRES']
    database='recovery_'+uuid4().hex
    dump=subprocess.check_output(['docker','exec',container,'pg_dump','-U','postgres','--no-owner','postgres'])
    pg(f'create database {database};')
    try:
        subprocess.run(['docker','exec','-i',container,'psql','-Xq','-v','ON_ERROR_STOP=1','-U','postgres','-d',database],input=dump,check=True,capture_output=True)
        value=subprocess.check_output(['docker','exec',container,'psql','-XqAt','-U','postgres','-d',database,'-c',
            f"select confirmed from reivro_cloud.task_submissions where id='{data['id']}';"])
        assert value.strip()==b't'
        state=subprocess.check_output(['docker','exec',container,'psql','-XqAt','-U','postgres','-d',database,'-c',
            f"select state from reivro_cloud.task_policies where id='{policy['id']}';"])
        assert state.strip()==b'revoked'
    finally:
        pg(f'drop database {database};')


def test_trusted_worker_verified_result_and_worker_cannot_confirm(pg,case):
    agent,_,_,_,data=case
    call(pg,agent,'submit',data)
    request,lease=claim(pg,data)
    assert finish(pg,request,lease,'VERIFIED')['result']['status']=='VERIFIED'
    assert call(pg,agent,'read',data)['result']['status']=='VERIFIED'
    assert 'Denied' in call(pg,WORKER,'confirm',data,False)
    assert 'completed' in finish(pg,request,lease,'VERIFIED',False)


@pytest.mark.parametrize('syntax_state', ['running', 'completed', 'task_first'])
def test_syntax_and_task_on_same_revision_are_independent(pg, case, syntax_state):
    from test_scop_firewall_checks import rpc
    agent, _, _, _, data = case
    call(pg, agent, 'submit', data)
    request = {**data, 'repository': 'example/fixture', 'base_ref': 'main',
               'installation_id': 201, 'delivery': str(uuid4()),
               'pr': int(uuid4().hex[:6], 16) + 10000,
               'base_sha': 'a' * 40, 'verifier': 'task-completion-v1'}
    if syntax_state == 'task_first':
        task_lease = call(pg, WORKER, 'claim', request)
    syntax_lease = rpc(pg, WORKER, 'claim_durable', request)
    if syntax_state == 'completed':
        rpc(pg, WORKER, 'finish_durable', {**request, **syntax_lease,
            'report': {'status': 'INCONCLUSIVE', 'rule': 'python-syntax-regression',
                       'verifier_version': 'verify-v2'}})
    if syntax_state != 'task_first':
        task_lease = call(pg, WORKER, 'claim', request)
    assert task_lease['state'] == 'running'
    assert task_lease['run_id'] != syntax_lease['run_id']
    assert 'Denied' in rpc(pg, WORKER, 'renew_durable', {**request, **task_lease}, valid=False)
    assert finish(pg, request, task_lease, 'VERIFIED')['result']['status'] == 'VERIFIED'
    assert rpc(pg, WORKER, 'claim_durable', request)['state'] == (
        'completed' if syntax_state == 'completed' else 'busy')


def test_distinct_contracts_same_revision_do_not_share_execution(pg, case):
    agent, _, _, contract, first = case
    second_contract = {**contract, 'id': str(uuid4())}
    call(pg, REVIEWER, 'approve_contract', second_contract)
    second = {**first, 'id': str(uuid4()), 'contract_id': second_contract['id']}
    call(pg, agent, 'submit', first)
    call(pg, agent, 'submit', second)
    request, lease = claim(pg, first)
    second_request = {**request, **second}
    with ThreadPoolExecutor(2) as pool:
        claims = list(pool.map(lambda _: call(pg, WORKER, 'claim', second_request), range(2)))
    assert sorted(item['state'] for item in claims) == ['busy', 'running']
    other_lease = next(item for item in claims if item['state'] == 'running')
    assert other_lease['run_id'] != lease['run_id']
    assert finish(pg, request, lease, 'VERIFIED')['result']['status'] == 'VERIFIED'
    assert call(pg, REVIEWER, 'read', second)['result'] is None
    assert finish(pg, second_request, other_lease)['result']['status'] == 'INCOMPLETE'
    assert call(pg, WORKER, 'claim', request)['state'] == 'completed'


def test_incremental_upgrade_preserves_existing_syntax_run(pg):
    assert pg("select outcome || ':' || (report->>'fixture') from reivro_cloud.runs "
              "where id='90000000-0000-0000-0000-000000000002' and task_submission_id is null;") == (
                  'INCONCLUSIVE:history-before-003')
