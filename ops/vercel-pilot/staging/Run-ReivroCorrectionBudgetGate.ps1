#requires -Version 5.1
[CmdletBinding()]
param([switch]$Review,[switch]$Execute,[string]$ReceiptPath,[string]$PgBin,[string]$CaPath)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
if ($Review -eq $Execute) { throw 'Select exactly one mode.' }

$source = Join-Path $PSScriptRoot 'Run-ReivroPolicyRevocationGate.ps1'
$tokens = $errors = $null
$ast = [System.Management.Automation.Language.Parser]::ParseFile($source,[ref]$tokens,[ref]$errors)
if (@($errors).Count) { throw 'Shared runner parse' }
foreach ($name in @('Read-Hidden','Sha256','Login','Send-Raw','Get-RpcField','Assert-RpcId','Json')) {
    $def = $ast.Find({param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -ceq $name},$false)
    if ($null -eq $def) { throw "Missing shared function: $name" }
    . ([scriptblock]::Create($def.Extent.Text))
}
$sendDefinition = ($ast.Find({param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -ceq 'Send-Raw'},$false)).Extent.Text

function Assert-Denial($Response, [int]$Http, [string]$Code, [string]$Message) {
    if ($Response.Status -ne $Http -or (Get-RpcField $Response.Body 'code') -cne $Code -or
        (Get-RpcField $Response.Body 'message') -cne $Message) {
        throw "Unexpected denial HTTP $($Response.Status)"
    }
}
function Assert-Submit($Response,[guid]$Id,[bool]$Replay) {
    Assert-RpcId $Response $Id
    $state = Get-RpcField $Response.Body 'state'
    if (($Replay -and $state -cne 'duplicate') -or (-not $Replay -and $null -ne $state)) {
        throw 'Unexpected submit response'
    }
}
if ($Review) {
    $id = [guid]'12345678-1234-4234-8234-123456789abc'
    $reply = [pscustomobject]@{Success=$true;Status=200;Action='submit';Body=(('{"id":"' + $id + '"}') | ConvertFrom-Json)}
    Assert-Submit $reply $id $false
    $reply.Body = ('{"id":"' + $id + '","state":"duplicate"}') | ConvertFrom-Json
    Assert-Submit $reply $id $true
    $reply.Status = 403
    $reply.Body = '{"code":"42501","message":"Correction not authorized"}' | ConvertFrom-Json
    Assert-Denial $reply 403 '42501' 'Correction not authorized'
    $reply.Body = '{"code":"42501","message":"Correction budget exhausted"}' | ConvertFrom-Json
    Assert-Denial $reply 403 '42501' 'Correction budget exhausted'
    Write-Output 'CORRECTION_BUDGET_KIT_REVIEW_PASS'
    return
}

function Read-Db([string]$File) {
    $old = [Environment]::GetEnvironmentVariable('PGPASSWORD','Process')
    $oldCa = [Environment]::GetEnvironmentVariable('PGSSLROOTCERT','Process')
    try {
        $env:PGPASSWORD = $dbPassword
        $env:PGSSLROOTCERT = $CaPath
        $rows = @(& $psql '-X' '-qAtw' '-v' 'ON_ERROR_STOP=1' '-d' 'host=aws-1-us-west-1.pooler.supabase.com port=5432 user=postgres.lbklqqqbmeyseeccdqog dbname=postgres sslmode=verify-full connect_timeout=10' '-v' "contract_id=$contractId" '-f' $File)
        if ($LASTEXITCODE -ne 0 -or $rows.Count -ne 1) { throw 'Read-only SQL failed' }
        ConvertFrom-Json -InputObject $rows[0]
    } finally {
        [Environment]::SetEnvironmentVariable('PGPASSWORD',$old,'Process')
        [Environment]::SetEnvironmentVariable('PGSSLROOTCERT',$oldCa,'Process')
    }
}

function Invoke-SubmitRace([string[]]$Payloads) {
    $pool = [RunspaceFactory]::CreateRunspacePool(1,2)
    $ready = [Threading.CountdownEvent]::new(2)
    $gate = [Threading.ManualResetEventSlim]::new($false)
    $jobs = @()
    try {
        $pool.Open()
        foreach ($payload in $Payloads) {
            $job = [PowerShell]::Create()
            $job.RunspacePool = $pool
            [void]$job.AddScript({
                param($http,$jwt,$json,$ready,$gate,$definition)
                $ErrorActionPreference = 'Stop'
                $script:client = $http
                . ([scriptblock]::Create($definition))
                [void]$ready.Signal()
                if (-not $gate.Wait(10000)) { throw 'Barrier timeout' }
                Send-Raw $jwt $json 'submit'
            }).AddArgument($client).AddArgument($agent.Token).AddArgument($payload).AddArgument($ready).AddArgument($gate).AddArgument($sendDefinition)
            $jobs += [pscustomobject]@{PowerShell=$job;Handle=$job.BeginInvoke()}
        }
        if (-not $ready.Wait(10000)) { throw 'Workers missed barrier' }
        $gate.Set()
        foreach ($job in $jobs) {
            $result = @($job.PowerShell.EndInvoke($job.Handle))
            if ($job.PowerShell.HadErrors -or $result.Count -ne 1) { throw 'Race response uncertain' }
            $result[0]
        }
    } finally {
        $gate.Set()
        foreach ($job in $jobs) { $job.PowerShell.Dispose() }
        $pool.Dispose()
        $gate.Dispose()
        $ready.Dispose()
    }
}
function New-Submission([guid]$Id,[object]$Parent) {
    $payload = @{repository_id=$repoId;id=$Id;contract_id=$contractId;version=1;digest=$digest;head_sha=(Sha256 ($Id.ToString())).Substring(0,40)}
    if ($null -ne $Parent) { $payload.parent = $Parent }
    $payload
}
function Complete-Incomplete($Submission,[int]$Pr) {
    $request = @{repository_id=$repoId;installation_id=$before.installation_id;repository=$before.repository;base_ref=$before.base_ref;
        id=$Submission.id;delivery=$Submission.id;pr=$Pr;base_sha=$base;head_sha=$Submission.head_sha;digest=$digest;verifier='task-completion-v1'}
    $claim = Send-Raw $worker.Token (Json 'claim' $request) 'claim'
    Assert-RpcId $claim $Submission.id
    $run = [guid](Get-RpcField $claim.Body 'run_id')
    $attempt = [guid](Get-RpcField $claim.Body 'attempt_id')
    $policies = Get-RpcField $claim.Body 'policy_set'
    if ((Get-RpcField $claim.Body 'state') -cne 'running' -or (Get-RpcField $claim.Body 'fence') -ne 1 -or
        $run -eq [guid]::Empty -or $attempt -eq [guid]::Empty -or $policies -isnot [array] -or $policies.Count -ne 0) { throw 'Claim shape' }
    $result = @{status='INCOMPLETE';base_sha=$base;head_sha=$Submission.head_sha;digest=$digest;verifier='task-completion-v1';
        policy_set=$policies;evidence=@{kind='synthetic-correction-budget-v1';digest=(Sha256 ("synthetic-incomplete:" + $Submission.id))}}
    $close = Send-Raw $worker.Token (Json 'finish' @{repository_id=$repoId;installation_id=$before.installation_id;
        id=$Submission.id;run_id=$run;attempt_id=$attempt;fence=1;result=$result}) 'finish'
    Assert-RpcId $close $Submission.id
    if ((Get-RpcField $close.Body 'state') -cne 'completed' -or
        (Get-RpcField (Get-RpcField $close.Body 'result') 'status') -cne 'INCOMPLETE') { throw 'Finish shape' }
    $run
}
function Authorize-Correction($Identity,[guid]$Id) {
    Send-Raw $Identity.Token (Json 'authorize_correction' @{repository_id=$repoId;id=$Id}) 'authorize_correction'
}

$client = $handler = $reviewer = $worker = $agent = $dbPassword = $key = $null
$stage = 'initialization'
$started = $false
$contractId = [guid]::NewGuid()
$repoId = [long]8429016789324529
$stateSql = Join-Path $PSScriptRoot 'snapshot_staging_correction_budget.sql'
try {
    if ([string]::IsNullOrWhiteSpace($ReceiptPath) -or (Test-Path -LiteralPath $ReceiptPath)) { throw 'Receipt exists or missing path' }
    $psql = (Resolve-Path -LiteralPath (Join-Path $PgBin 'psql.exe')).Path
    if ((& $psql --version) -notmatch 'PostgreSQL\)\s+19') { throw 'Expected PostgreSQL 19' }
    $CaPath = (Resolve-Path -LiteralPath $CaPath).Path
    $dbPassword = Read-Hidden 'PostgreSQL staging password'
    $preflight = Read-Db (Join-Path $PSScriptRoot 'preflight_staging_correction_budget.sql')
    foreach ($guard in $preflight.PSObject.Properties) {
        if ($guard.Value -isnot [bool] -or -not $guard.Value) { throw "Preflight $($guard.Name)" }
    }
    $before = Read-Db $stateSql
    if ($before.journal -ne 75 -or $before.sequence -ne 75 -or -not $before.is_called -or @($before.events).Count -ne 0) { throw 'Baseline drift' }

    Add-Type -AssemblyName System.Net.Http
    $handler = [Net.Http.HttpClientHandler]::new()
    $handler.AllowAutoRedirect = $false
    $handler.UseCookies = $false
    $handler.MaxConnectionsPerServer = 4
    $client = [Net.Http.HttpClient]::new($handler)
    $client.BaseAddress = [uri]'https://lbklqqqbmeyseeccdqog.supabase.co'
    $client.Timeout = [TimeSpan]::FromSeconds(12)
    $key = (Read-Hidden 'Staging publishable key').Trim()
    if ($key -cnotmatch '^sb_publishable_[A-Za-z0-9_-]+$') { throw 'Publishable key' }
    $client.DefaultRequestHeaders.Add('apikey',$key)
    $key = $null
    $stage = 'Auth'
    $reviewer = Login 'Reviewer A' ((Read-Hidden 'Reviewer A email').Trim()) (Read-Hidden 'Reviewer A password')
    $agent = Login 'Agent A' ((Read-Hidden 'Agent A email').Trim()) (Read-Hidden 'Agent A password')
    $worker = Login 'Worker A' ((Read-Hidden 'Worker A email').Trim()) (Read-Hidden 'Worker A password')
    if ($reviewer.Id -ne [guid]'18c4dc88-f51b-462e-a87e-c43a494f2a66' -or
        $agent.Id -ne [guid]'0dae2b29-adaa-48b6-9a96-e9ac646b2a7a' -or
        $worker.Id -ne [guid]'70e74944-e39e-4aa2-90ce-a94e8549c2d4') { throw 'Unexpected identities' }

    $digestDoc = Read-Db $stateSql
    if ($digestDoc.journal -ne 75 -or $digestDoc.sequence -ne 75 -or -not $digestDoc.is_called -or
        $digestDoc.protected_hash -cne $before.protected_hash) { throw 'Pre-write drift' }
    $base = $digestDoc.base_sha
    $digest = $digestDoc.digest
    $root = New-Submission ([guid]::NewGuid()) $null
    $left = New-Submission ([guid]::NewGuid()) $root.id
    $right = New-Submission ([guid]::NewGuid()) $root.id
    $secondId = [guid]::NewGuid()
    $reuseId = [guid]::NewGuid()
    $racePayloads = @((Json 'submit' $left),(Json 'submit' $right))
    $stage = 'confirmation'
    if ((Read-Host 'Type STAGING-CORRECTION-BUDGET-APPROVED') -cne 'STAGING-CORRECTION-BUDGET-APPROVED') { throw 'Confirmation mismatch' }
    $plan = [ordered]@{state='PLANNED';contract=$contractId;root=$root;left=$left;right=$right;second=$secondId;reuse=$reuseId;
        race_payloads=$racePayloads;protected_hash=$before.protected_hash}
    $stream = [IO.File]::Open($ReceiptPath,[IO.FileMode]::CreateNew)
    try {
        $bytes = [Text.Encoding]::UTF8.GetBytes((ConvertTo-Json $plan -Depth 12))
        $stream.Write($bytes,0,$bytes.Length)
        $stream.Flush($true)
    } finally { $stream.Dispose() }

    $started = $true
    $stage = 'root'
    $approval = Send-Raw $reviewer.Token (Json 'approve_contract' @{repository_id=$repoId;id=$contractId;version=1;digest=$digest;document=$digestDoc.document}) 'approve_contract'
    Assert-RpcId $approval $contractId
    if ((Get-RpcField $approval.Body 'digest') -cne $digest) { throw 'Approval digest' }
    Assert-Submit (Send-Raw $agent.Token (Json 'submit' $root) 'submit') $root.id $false
    $rootRun = Complete-Incomplete $root 9
    $stage = 'authorization and race'
    Assert-Denial (Send-Raw $agent.Token $racePayloads[0] 'submit') 403 '42501' 'Correction not authorized'
    Assert-Denial (Authorize-Correction $agent $root.id) 403 '42501' 'Denied task role'
    Assert-RpcId (Authorize-Correction $reviewer $root.id) $root.id
    $responses = @(Invoke-SubmitRace $racePayloads)
    if ($responses.Count -ne 2) { throw 'Expected two responses' }
    $accepted = @($responses | Where-Object Success)
    $denied = @($responses | Where-Object { -not $_.Success })
    if ($accepted.Count -ne 1 -or $denied.Count -ne 1) { throw 'Expected one winner' }
    Assert-Denial $denied[0] 403 '42501' 'Correction not authorized'
    $index = if ($responses[0].Success) { 0 } else { 1 }
    $first = if ($index -eq 0) { $left } else { $right }
    Assert-Submit $accepted[0] $first.id $false
    Assert-Submit (Send-Raw $agent.Token $racePayloads[$index] 'submit') $first.id $true
    $reuse = New-Submission $reuseId $root.id
    Assert-Denial (Send-Raw $agent.Token (Json 'submit' $reuse) 'submit') 403 '42501' 'Correction not authorized'
    $stage = 'budget'
    $firstRun = Complete-Incomplete $first 10
    Assert-RpcId (Authorize-Correction $reviewer $first.id) $first.id
    $second = New-Submission $secondId $first.id
    Assert-Submit (Send-Raw $agent.Token (Json 'submit' $second) 'submit') $second.id $false
    $secondRun = Complete-Incomplete $second 11
    Assert-Denial (Authorize-Correction $reviewer $second.id) 403 '42501' 'Correction budget exhausted'

    $stage = 'postcheck'
    $after = Read-Db $stateSql
    if ($after.journal -ne 90 -or $after.sequence -ne 90 -or -not $after.is_called -or
        $after.protected_hash -cne $before.protected_hash -or $after.contracts -ne 9 -or
        $after.submissions -ne 11 -or $after.runs -ne 11 -or $after.leases -ne 11 -or
        $after.used_corrections -ne 2 -or $after.corrections -ne 2 -or $after.completed -ne 3) { throw 'Postcheck inventory' }
    $wanted = @()
    $wanted += "task_approve_contract|$($reviewer.Id)|$contractId"
    foreach ($item in @(@($root.id,$rootRun),@($first.id,$firstRun),@($second.id,$secondRun))) {
        $wanted += "task_submit|$($agent.Id)|$($item[0])","lease_claim|$($worker.Id)|$($item[1])",
                   "task_claim|$($worker.Id)|$($item[0])","task_finish|$($worker.Id)|$($item[0])"
        if ($item[0] -ne $second.id) { $wanted += "task_authorize_correction|$($reviewer.Id)|$($item[0])" }
    }
    if (($wanted -join ',') -cne (@($after.events) -join ',')) { throw 'Journal actor, subject or order mismatch' }
    $plan.state = 'COMPLETED'
    $plan.winner = $first.id
    $plan.journal = 90
    $plan.responses = @($responses | ForEach-Object { $_.Status })
    ConvertTo-Json $plan -Depth 12 | Set-Content -LiteralPath $ReceiptPath -Encoding UTF8
    Write-Output 'CORRECTION_BUDGET_OPERATIONAL_PASS journal=90/true'
} catch {
    if ($started) {
        try {
            $observed = Read-Db $stateSql
            Write-Output "RECONCILE_READ_ONLY journal=$($observed.journal) sequence=$($observed.sequence)/$($observed.is_called) corrections=$($observed.corrections)"
        } catch { Write-Output 'FAIL read-only reconciliation' }
    }
    throw "FAIL $stage; preserve receipt"
} finally {
    $reviewer = $agent = $worker = $dbPassword = $key = $null
    if ($null -ne $client) { $client.Dispose() }
    elseif ($null -ne $handler) { $handler.Dispose() }
}
