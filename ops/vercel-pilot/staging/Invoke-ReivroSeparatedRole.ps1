#requires -Version 5.1
[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidateSet('Agent','Reviewer','Worker')][string]$Role,
    [Parameter(Mandatory)][string]$RequestPath,
    [switch]$Gate651,
    [switch]$Execute
)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$roles = @{
    Agent = @{ Id = '0dae2b29-adaa-48b6-9a96-e9ac646b2a7a'; Actions = @('submit','read') }
    Reviewer = @{ Id = '18c4dc88-f51b-462e-a87e-c43a494f2a66'; Actions = @('approve_contract','confirm','approve_policy','revoke_policy','authorize_correction','read') }
    Worker = @{ Id = '70e74944-e39e-4aa2-90ce-a94e8549c2d4'; Actions = @('claim','renew','fail','finish','read') }
}
$policy = $roles[$Role]
$item = Get-Item -LiteralPath $RequestPath
if ($item.PSIsContainer -or $item.Length -gt 65536) { throw 'Invalid request file' }
$inputDoc = Get-Content -LiteralPath $RequestPath -Raw | ConvertFrom-Json
if ($inputDoc.action -isnot [string] -or $inputDoc.action -cnotin $policy.Actions -or
    $inputDoc.request -isnot [pscustomobject] -or $inputDoc.request.repository_id -ne [long]8429016789324529 -or
    [guid]$inputDoc.request.id -eq [guid]::Empty) { throw 'Request outside role or project' }

# Load only transport helpers from the reviewed kit. Never execute its multi-role entry point.
$tokens = $errors = $null
$sourceAst = [System.Management.Automation.Language.Parser]::ParseFile(
    (Join-Path $PSScriptRoot 'Run-ReivroPolicyRevocationGate.ps1'),[ref]$tokens,[ref]$errors)
if (@($errors).Count -ne 0) { throw 'Shared client parse failed' }
foreach ($name in @('Read-Hidden','Sha256','Login','Send-Raw','Json')) {
    $fn = $sourceAst.Find({
        param($node)
        $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -ceq $name
    },$false)
    if ($null -eq $fn) { throw 'Missing shared client helper' }
    . ([scriptblock]::Create($fn.Extent.Text))
}
if ($Gate651) {
    . (Join-Path $PSScriptRoot 'ReivroTrustBoundary651.ps1')
    $payload = Get-Reivro651Payload $Role $inputDoc
} else {
    $payload = Json $inputDoc.action $inputDoc.request
}
$hash = Sha256 $payload
Write-Output "role=$Role action=$($inputDoc.action) subject=$($inputDoc.request.id) sha256=$hash"
if (-not $Execute) { return }

if ($Role -eq 'Reviewer') {
    # Print the exact serialized request. Escape terminal controls in the display.
    Write-Host ([regex]::Replace($payload,'[^\x20-\x7e]',{
        param($match)
        '\u{0:x4}' -f [int][char]$match.Value
    }))
    if ((Read-Host "Type REVIEW-$hash to send the displayed request") -cne "REVIEW-$hash") {
        throw 'Human confirmation did not match'
    }
}

Add-Type -AssemblyName System.Net.Http
$oldTls = [Net.ServicePointManager]::SecurityProtocol
$script:client = $null
$identity = $key = $handler = $null
try {
    [Net.ServicePointManager]::SecurityProtocol = $oldTls -bor [Net.SecurityProtocolType]::Tls12
    $handler = [Net.Http.HttpClientHandler]::new()
    $handler.AllowAutoRedirect = $false
    $handler.UseCookies = $false
    $script:client = [Net.Http.HttpClient]::new($handler)
    $script:client.BaseAddress = [uri]'https://lbklqqqbmeyseeccdqog.supabase.co'
    $script:client.Timeout = [TimeSpan]::FromSeconds(12)
    $key = (Read-Hidden 'Staging publishable key').Trim()
    if ($key -cnotmatch '^sb_publishable_[A-Za-z0-9_-]+$') { throw 'Expected publishable staging key' }
    $script:client.DefaultRequestHeaders.Add('apikey',$key)
    $key = $null
    $identity = Login $Role ((Read-Hidden "$Role email").Trim()) (Read-Hidden "$Role password")
    if ($Gate651) { Assert-Reivro651Identity $policy.Id $identity }
    elseif ($identity.Id -ne [guid]$policy.Id -or
        $identity.Token -cnotmatch '^[A-Za-z0-9_-]+(\.[A-Za-z0-9_-]+){2}$') { throw 'Unexpected identity' }
    $response = Send-Raw $identity.Token $payload $inputDoc.action
    if (-not $response.Success) { throw "RPC HTTP $($response.Status)" }
    if ($Gate651) { Assert-Reivro651Response $Role $response.Body }
    Write-Output "RPC HTTP $($response.Status) actor=$($identity.Id) sha256=$hash"
    # The worker needs claim scope and fence to continue. Keep stdout inside its own boundary.
    if ($Role -eq 'Worker' -or $inputDoc.action -ceq 'read') {
        ConvertTo-Json -InputObject $response.Body -Depth 30 -Compress
    }
} finally {
    $identity = $key = $null
    if ($null -ne $script:client) { $script:client.Dispose(); $script:client = $null }
    elseif ($null -ne $handler) { $handler.Dispose() }
    [Net.ServicePointManager]::SecurityProtocol = $oldTls
}
