# REIVRO 6.4 — Policy revocation gate kit (prepared only)

**Status: PREPARED / NO HOSTED EXECUTION AUTHORIZED.** Branch docs/reivro-6-4-policy-revocation-kit.

## Post-55 independent audit — still pending direct read-only evidence
Founder reported IDEMPOTENCY_REDELIVERY_SINGLE_EFFECT_PASS, contiguous journal 55/true, fence 1, single durable effect and 5 fixtures. Receipt is local/private:
C:\Users\LENOVO\REIVRO-Backups\reivro-staging-20261127-183321-65f72840\idempotency-redelivery-gate-receipt.json

The GitHub HANDOFF's previously independently verified baseline was journal 50/true and 4 fixtures. No direct read-only staging session was available to this publication. Hence DO NOT record POST_55_AUDIT_PASS.

Before another operational gate, independently audit using REPEATABLE READ READ ONLY:
- journal sequence exactly 1..55, is_called=true, zero entries after 55;
- inventory 5/5/5/5, all five fixtures internally consistent and fixtures 1–4 unchanged;
- latest fixture: fence 1, one run/lease/attempt, one durable submission/claim effect; compare sanitized receipt IDs and exact payload hashes;
- no prepared transactions, unexpected outcomes, decisions, grants or active writers;
- note absolute timestamp, schema/SQL version and evidence checksums in HANDOFF.
On mismatch: FAIL CLOSED and preserve evidence. Do not replay the completed idempotency gate.

## Next security gate — design only
Use one independent synthetic fixture per scenario; never mutate the 5 existing fixtures.

| Fixture (planning label) | Scenario | Acceptance |
| --- | --- | --- |
| F6 | Revoke approved policy after claim but before finish | Revoked decision cannot support VERIFIED; report denial or INCONCLUSIVE according to actual contract |
| F7a and F7b | Competing revoke and finish with separate lock orders | Serialized by project lock, journal confirms actual order; no double finish or stale approval |
| F8 | Change the approved policy_set during attempt | Finish must become INCONCLUSIVE when contract requires it, not VERIFIED |
| F9 | Human authority checks | Reviewer permitted; agent/worker/viewer/other project/member removed with still-valid JWT denied |
| F10 | Reuse revoked approval in replay/new attempt | No authorization revival, no improper report/protection, no duplicate persistent effect |

These are scenario labels, NOT database IDs. All identities/UUIDs must be unique and allocated only when a separately authorized runner is implemented.

## Required controls
- Revalidate policy version, approval and revocation at finish while holding the project lock.
- Enforce attempt UUID, fence, lease, expiry, actor membership and project authorization.
- Never share reviewer secrets with agent/worker; keep SQL/HTTP errors sanitized.
- Unknown outcome: stop writes, reconcile read-only, no blind replay.
- Protect previously verified fixtures; compare before/after hashes, inventory, journal and grants.
- No DDL, new grants, restore, cleanup, inference, deploy, production, GitHub Checks or additional expense.

## Published offline preparation test
ops/vercel-pilot/staging/Test-ReivroPolicyRevocationKitPreparation.ps1

Performs PowerShell 5.1 parser checks, runs the already-validated idempotency classifier and existing -InitializationTest to verify script startup; never calls Auth/DB/RPC itself or starts operational staging mode. The initialization path exits before credential prompts/network operations in the previously inspected runner. These checks remain UNEXECUTED on user's Windows host.

## Fully populated PS 5.1 invocation (offline preparation only)
The operator's historical worktree must contain this newly published script (e.g. through a separate new checkout); do not overwrite existing files.

    & {
      $ErrorActionPreference = 'Stop'
      $Repository = 'C:\Users\LENOVO\REIVRO-Backups\reivro-staging-20261127-183321-65f72840\renew-fail-gate-28a44c69'
      $PlanPath = 'C:\Users\LENOVO\REIVRO-Backups\reivro-staging-20261127-183321-65f72840\control-plane-fixture-a-plan.json'
      $PgBin = 'C:\Program Files\PostgreSQL\19\bin'
      $CaPath = 'C:\Users\LENOVO\Downloads\prod-ca-2021.crt'
      $PowerShellExe = Join-Path $PSHOME 'powershell.exe'
      $KitPath = Join-Path $Repository 'ops\vercel-pilot\staging\Test-ReivroPolicyRevocationKitPreparation.ps1'
      foreach ($Path in @($Repository,$PlanPath,$PgBin,$CaPath,$PowerShellExe,$KitPath)) {
        if (-not (Test-Path -LiteralPath $Path)) { throw "Missing: $Path" }
      }
      $Arguments = @('-NoLogo','-NoProfile','-ExecutionPolicy','Bypass','-File',$KitPath,
        '-Repository',$Repository,'-PlanPath',$PlanPath,'-PgBin',$PgBin,'-CaPath',$CaPath)
      & $PowerShellExe @Arguments
      if ($LASTEXITCODE -ne 0) { throw 'KIT_PREPARATION_FAILED' }
    }

**Important:** This command is preparation-only, not the revocation operational gate. Existing local worktree has not been modified. Windows PowerShell 5.1 execution must be performed by operator in the correct branch/checkout, not assumed successful here.

## Handoff state
JOURNAL_55_REPORTED / POST_55_INDEPENDENT_AUDIT_PENDING / POLICY_GATE_PREPARED_ONLY / NO_STAGING_EXECUTION_AUTHORIZED.
