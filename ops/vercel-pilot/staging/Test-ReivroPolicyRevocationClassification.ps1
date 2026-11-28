#requires -Version 5.1
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot 'ReivroPolicyRevocationClassification.ps1')
$a=Get-ReivroPolicyRevocationClassification 'task_revoke_policy' 'INCONCLUSIVE' 'policy_set_changed'
if(-not $a.Pass-or$a.Order-cne'revoke_then_finish'){throw 'revoke-first rejected'}
Write-Output 'PASS classifier-revoke-then-finish-inconclusive'
$b=Get-ReivroPolicyRevocationClassification 'task_finish' 'VERIFIED' $null
if(-not $b.Pass-or$b.Order-cne'finish_then_revoke'){throw 'finish-first rejected'}
Write-Output 'PASS classifier-finish-then-revoke-verified'
foreach($bad in @(
 (Get-ReivroPolicyRevocationClassification 'task_revoke_policy' 'VERIFIED' $null),
 (Get-ReivroPolicyRevocationClassification 'task_finish' 'INCONCLUSIVE' 'policy_set_changed'),
 (Get-ReivroPolicyRevocationClassification 'unknown' 'VERIFIED' $null)
)){if($bad.Pass){throw 'Invalid classification accepted'}}
Write-Output 'PASS classifier-rejects-inverted-and-unknown-results'
Write-Output 'POLICY_REVOCATION_CLASSIFIER_PASS'
