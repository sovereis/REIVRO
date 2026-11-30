#requires -Version 5.1
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'ReivroTrustBoundary651.ps1')

function Require-Denial([scriptblock]$Probe) {
    try { & $Probe | Out-Null } catch { return }
    throw 'FAIL expected denial'
}

$review = '{"action":"approve_contract","request":{"repository_id":8429016789324529,"version":1,"digest":"03e9791fd1437d534bf795dc8c00739e509693a73d8844fe2dfa7d7596a273d2","id":"bd94c740-3494-4da9-8d6f-75e3f50db7ac","document":{"base_sha":"07fc0b907d3aa9659ea7541f80acf6c18586e645","criteria":[{"kind":"exists","path":"guide.md"}]}}}'
$doc = ConvertFrom-Json $review
$payload = Get-Reivro651Payload Reviewer $doc
$sha = [Security.Cryptography.SHA256]::Create()
try {
    $hash = [BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($payload))).Replace('-','').ToLowerInvariant()
} finally { $sha.Dispose() }
if ($hash -cne 'f19884a3f84f422435d6855ff943748d17797315911a110904bfee4766be065d') {
    throw 'FAIL reviewed payload hash'
}
Require-Denial { Get-Reivro651Payload Agent $doc }
Require-Denial { Get-Reivro651Payload Worker $doc }
$doc.request.document.criteria[0].path = 'changed.md'
Require-Denial { Get-Reivro651Payload Reviewer $doc }
$doc = ConvertFrom-Json $review
$doc.request | Add-Member -NotePropertyName actor -NotePropertyValue '18c4dc88-f51b-462e-a87e-c43a494f2a66'
Require-Denial { Get-Reivro651Payload Reviewer $doc }

$reviewer = [guid]'18c4dc88-f51b-462e-a87e-c43a494f2a66'
$session = [pscustomobject]@{Id=$reviewer;Token='synthetic.test.marker'}
Assert-Reivro651Identity $reviewer $session
$session.Id = [guid]'0dae2b29-adaa-48b6-9a96-e9ac646b2a7a'
Require-Denial { Assert-Reivro651Identity $reviewer $session }
Assert-Reivro651Response Reviewer ([pscustomobject]@{
    id='bd94c740-3494-4da9-8d6f-75e3f50db7ac'
    digest='03e9791fd1437d534bf795dc8c00739e509693a73d8844fe2dfa7d7596a273d2'
})
Require-Denial { Assert-Reivro651Response Agent ([pscustomobject]@{
    id='41baed43-fc2d-4d0b-a210-48157b259bec'; state='duplicate'
}) }
Require-Denial { Assert-Reivro651Response Worker ([pscustomobject]@{
    id='41baed43-fc2d-4d0b-a210-48157b259bec'
}) }
Write-Output 'TRUST_BOUNDARY_651_OFFLINE_PASS'
