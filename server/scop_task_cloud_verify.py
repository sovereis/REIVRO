"""Build a static task_dispatch finish result from a trusted claim and Git objects.

Transport and role decisions stay with the caller. This bridge is exercised
against the disposable database, and supports only exists policies.
"""
from hashlib import sha256
from hmac import compare_digest
import json

from . import scop_task_policy as policies
from . import scop_task_verification as task
from .scop_agent_integration import validate, uuid_text


def policy_path(policy_id):
    return f".reivro/protections/{uuid_text(policy_id)}.json"


def build_result(claim, submission, git):
    item = validate(submission)
    contract = task.task_contract(claim["contract"])
    digest = claim["digest"]
    if (claim.get("state") != "running" or claim.get("verifier") != task.RULE
            or claim.get("id") != item["event_id"]
            or not isinstance(digest, str) or not task.DIGEST.fullmatch(digest)
            or claim.get("base_sha") != contract["base_sha"]
            or claim.get("head_sha") != item["head_sha"]
            or contract["task_id"] != item["task_id"] or contract["project"] != item["project"]):
        raise ValueError("Claim, contract and submission do not match")
    if any(rule["kind"] not in {"exists", "changed", "blob_sha256"} for rule in contract["criteria"]):
        raise ValueError("Expected static Git criteria")

    snapshot = claim["policy_set"]
    if not isinstance(snapshot, list) or len(snapshot) > 32:
        raise ValueError("Invalid policy snapshot")
    rules = {}
    for entry in snapshot:
        if not isinstance(entry, dict) or set(entry) != {"id", "digest", "document"}:
            raise ValueError("Invalid policy entry")
        policy_id = uuid_text(entry["id"])
        document = entry["document"]
        if (policy_id in rules or not isinstance(document, dict) or set(document) != {"kind", "path"}
                or document["kind"] != "exists" or not task.valid_path(document["path"])):
            raise ValueError("Unsupported policy in the disposable bridge")
        # For this narrow schema all keys are ASCII and both have equal length.
        # Sorted JSON with default spacing matches PostgreSQL jsonb::text.
        expected = sha256(json.dumps(document, sort_keys=True).encode("ascii")).hexdigest()
        if not isinstance(entry["digest"], str) or not compare_digest(entry["digest"], expected):
            raise ValueError("Policy digest mismatch")
        if git.blob(contract["base_sha"], policy_path(policy_id), digest=True) != expected:
            raise ValueError("Approved policy artifact unavailable at BASE")
        rules[policy_id] = document

    assessment = task.inspect(contract, git, item["head_sha"], {}, policies=rules)
    if assessment.get("observed_head_sha") != item["head_sha"]:
        raise ValueError("Independent Git evidence unavailable")
    violated = [
        {"id": policy_id, "failure_keys": [
            policies.failure_key(item["project"], rules[policy_id], path) for path in paths
        ]}
        for policy_id, paths in assessment.pop("policy_set_paths").items() if paths
    ]
    evidence = {"assessment": assessment, "violated_policies": violated}
    encoded = json.dumps(evidence, sort_keys=True, separators=(",", ":")).encode("ascii")
    return {
        "status": "POLICY_VIOLATION" if violated else assessment["status"],
        "base_sha": contract["base_sha"],
        "head_sha": item["head_sha"],
        "digest": digest,
        "verifier": task.RULE,
        "policy_set": snapshot,
        "evidence": {**evidence, "digest": sha256(encoded).hexdigest()},
    }
