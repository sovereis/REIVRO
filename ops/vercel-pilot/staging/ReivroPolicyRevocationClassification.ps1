#requires -Version 5.1
function Get-ReivroPolicyRevocationClassification([string]$FirstEvent,[string]$ResultStatus,[string]$Reason) {
    $revokeFirst = $FirstEvent -ceq 'task_revoke_policy'
    $finishFirst = $FirstEvent -ceq 'task_finish'
    $expected = if ($revokeFirst) { 'INCONCLUSIVE' } elseif ($finishFirst) { 'VERIFIED' } else { 'INVALID' }
    $reasonOk = if ($revokeFirst) { $Reason -ceq 'policy_set_changed' } else { [string]::IsNullOrEmpty($Reason) }
    [pscustomobject]@{
        Order = if ($revokeFirst) { 'revoke_then_finish' } elseif ($finishFirst) { 'finish_then_revoke' } else { 'invalid' }
        ExpectedStatus = $expected
        Pass = (($revokeFirst -or $finishFirst) -and $ResultStatus -ceq $expected -and $reasonOk)
    }
}
