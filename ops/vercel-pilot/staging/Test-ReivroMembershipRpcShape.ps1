#requires -Version 5.1
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

function Test-TaskReadResponse([int]$Status, [string]$Json, [guid]$ExpectedId, [bool]$Allowed) {
    try { $Body = ConvertFrom-Json -InputObject $Json -ErrorAction Stop }
    catch { return $false }
    if ($Body -isnot [pscustomobject]) { return $false }
    if ($Allowed) {
        $Id = $Body.PSObject.Properties['id']
        return ($Status -eq 200 -and $null -ne $Id -and $Id.Value -ceq $ExpectedId.ToString())
    }
    $Code = $Body.PSObject.Properties['code']
    return ($Status -eq 403 -and $null -ne $Code -and $Code.Value -ceq '42501')
}

$Id = [guid]'9c1ec544-2856-41ac-ac39-58415c10e422'
$Read = '{"id":"9c1ec544-2856-41ac-ac39-58415c10e422","result":{"status":"INCONCLUSIVE"}}'
$Denied = '{"code":"42501","message":"Denied task role"}'
if (-not (Test-TaskReadResponse 200 $Read $Id $true) -or
    -not (Test-TaskReadResponse 403 $Denied $Id $false) -or
    (Test-TaskReadResponse 401 $Denied $Id $false) -or
    (Test-TaskReadResponse 403 '{}' $Id $false) -or
    (Test-TaskReadResponse 200 '{}' $Id $true)) {
    throw 'FAIL membership RPC response shape'
}
Write-Output 'MEMBERSHIP_RPC_SHAPE_PASS'
