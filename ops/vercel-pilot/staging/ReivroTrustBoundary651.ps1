#requires -Version 5.1

function Get-Reivro651Payload([string]$Role, $Document) {
    # Fixed wire bytes. The Reviewer payload matches the previously reviewed hash.
    $pinned = @{
        Reviewer = '{"action":"approve_contract","request":{"digest":"03e9791fd1437d534bf795dc8c00739e509693a73d8844fe2dfa7d7596a273d2","document":{"base_sha":"07fc0b907d3aa9659ea7541f80acf6c18586e645","criteria":[{"kind":"exists","path":"guide.md"}]},"id":"bd94c740-3494-4da9-8d6f-75e3f50db7ac","repository_id":8429016789324529,"version":1}}'
        Agent = '{"action":"submit","request":{"contract_id":"bd94c740-3494-4da9-8d6f-75e3f50db7ac","digest":"03e9791fd1437d534bf795dc8c00739e509693a73d8844fe2dfa7d7596a273d2","head_sha":"e0d50dd239f8c8c3c39df84187741009f7496d09","id":"41baed43-fc2d-4d0b-a210-48157b259bec","repository_id":8429016789324529,"version":1}}'
        Worker = '{"action":"read","request":{"id":"41baed43-fc2d-4d0b-a210-48157b259bec","repository_id":8429016789324529}}'
    }
    $expected = ConvertFrom-Json -InputObject $pinned[$Role]
    Assert-Reivro651Value $expected $Document
    $pinned[$Role]
}

function Assert-Reivro651Value($Expected, $Actual) {
    if ($Expected -is [pscustomobject]) {
        if ($Actual -isnot [pscustomobject]) { throw 'FAIL fixture value type' }
        $actualKeys = @($Actual.PSObject.Properties.Name)
        $expectedKeys = @($Expected.PSObject.Properties.Name)
        if ($actualKeys.Count -ne $expectedKeys.Count) { throw 'FAIL fixture fields' }
        foreach ($key in $expectedKeys) {
            if ($actualKeys -cnotcontains $key) { throw 'FAIL fixture field' }
            Assert-Reivro651Value $Expected.PSObject.Properties[$key].Value $Actual.PSObject.Properties[$key].Value
        }
    } elseif ($Expected -is [array]) {
        if ($Actual -isnot [array] -or $Actual.Count -ne $Expected.Count) { throw 'FAIL fixture array' }
        for ($i = 0; $i -lt $Expected.Count; $i++) {
            Assert-Reivro651Value $Expected[$i] $Actual[$i]
        }
    } elseif ($Expected -is [string]) {
        if ($Actual -isnot [string] -or $Actual -cne $Expected) { throw 'FAIL fixture value' }
    } elseif (($Actual -isnot [long] -and $Actual -isnot [int]) -or $Actual -ne $Expected) {
        throw 'FAIL fixture numeric value'
    }
}

function Assert-Reivro651Identity([guid]$Expected, $Identity) {
    if ($Identity.Id -ne $Expected -or
        $Identity.Token -cnotmatch '^[A-Za-z0-9_-]+(\.[A-Za-z0-9_-]+){2}$') {
        throw 'FAIL authenticated role identity'
    }
}

function Assert-Reivro651Response([string]$Role, $Body) {
    $contract = 'bd94c740-3494-4da9-8d6f-75e3f50db7ac'
    $submission = '41baed43-fc2d-4d0b-a210-48157b259bec'
    $digest = '03e9791fd1437d534bf795dc8c00739e509693a73d8844fe2dfa7d7596a273d2'
    if ($Body -isnot [pscustomobject]) { throw 'FAIL RPC response shape' }
    $expected = switch ($Role) {
        'Reviewer' { @{ id=$contract; digest=$digest } }
        'Agent' { @{ id=$submission } }
        'Worker' { @{
            id=$submission; contract_id=$contract; digest=$digest
            head_sha='e0d50dd239f8c8c3c39df84187741009f7496d09'; run_id=$null
        } }
    }
    foreach ($key in $expected.Keys) {
        $field = $Body.PSObject.Properties[$key]
        if ($null -eq $field -or $field.Value -cne $expected[$key]) { throw 'FAIL RPC response binding' }
    }
    if ($Role -eq 'Agent' -and $null -ne $Body.PSObject.Properties['state']) {
        throw 'FAIL expected fresh submit; reconcile read-only'
    }
}
