#requires -Version 5.1
[CmdletBinding()]
param(
 [Parameter(Mandatory=$true)][string]$Repository,
 [Parameter(Mandatory=$true)][string]$PlanPath,
 [Parameter(Mandatory=$true)][string]$PgBin,
 [Parameter(Mandatory=$true)][string]$CaPath
)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
# OFFLINE PREPARATION ONLY. No HTTP, PostgreSQL, Auth, RPC or staging writes.
$runner = Join-Path $Repository 'ops\vercel-pilot\staging\Run-ReivroIdempotencyRedeliveryGate.ps1'
$classifier = Join-Path $Repository 'ops\vercel-pilot\staging\Test-ReivroIdempotencyRedeliveryClassification.ps1'
$source = Join-Path $Repository 'ops\vercel-pilot\staging\ReivroIdempotencyRedeliveryClassification.ps1'
$psExe = Join-Path $PSHOME 'powershell.exe'
foreach ($path in @($Repository,$PlanPath,$PgBin,$CaPath,$runner,$classifier,$source,$psExe)) {
 if (-not (Test-Path -LiteralPath $path)) { throw "Missing prerequisite: $path" }
}
if ($PSVersionTable.PSVersion.Major -ne 5 -or $PSVersionTable.PSVersion.Minor -ne 1) {
 throw 'Require Windows PowerShell 5.1.'
}
foreach ($path in @($runner,$classifier,$source)) {
 $tokens = $null
 $errors = $null
 [void][System.Management.Automation.PSParser]::Tokenize(
   [IO.File]::ReadAllText($path),[ref]$tokens,[ref]$errors
 )
 if (@($errors).Count -ne 0) { throw "PowerShell parser failure in $path" }
 Write-Output "PASS parser: $path"
}
& $psExe '-NoLogo' '-NoProfile' '-ExecutionPolicy' 'Bypass' '-File' $classifier
if ($LASTEXITCODE -ne 0) { throw 'Classifier test failed.' }
Write-Output 'PASS: offline classifier'
# Existing InitializationTest exits before credentials, psql/HTTP or staging changes.
$arguments = @('-NoLogo','-NoProfile','-ExecutionPolicy','Bypass','-File',$runner,
 '-PlanPath',$PlanPath,'-Repository',$Repository,'-PgBin',$PgBin,
 '-CaPath',$CaPath,'-InitializationTest')
& $psExe @arguments
if ($LASTEXITCODE -ne 0) { throw 'Initialization test failed.' }
Write-Output 'PASS: initialization; no staging operation authorized'
Write-Output 'KIT_PREPARATION_ONLY_PASS'
