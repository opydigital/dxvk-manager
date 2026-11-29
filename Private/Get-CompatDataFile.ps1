function Get-CompatDataFile {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$FileName
    )

    $dataPath = Join-Path -Path (Join-Path -Path $script:ModuleRoot -ChildPath 'Data') -ChildPath $FileName
    if (-not (Test-Path -LiteralPath $dataPath -PathType Leaf)) {
        throw [System.IO.FileNotFoundException]::new(("Arquivo de dados nao encontrado: '{0}'." -f $dataPath))
    }

    $raw = Get-Content -LiteralPath $dataPath -Raw -Encoding UTF8
    return ($raw | ConvertFrom-Json)
}

function ConvertTo-CompatHashtable {
    [CmdletBinding()]
    param(
        [Parameter()]
        $InputObject
    )

    if ($null -eq $InputObject) {
        return @{}
    }

    if ($InputObject -is [hashtable]) {
        return $InputObject
    }

    $ht = @{}
    foreach ($prop in $InputObject.PSObject.Properties) {
        $ht[$prop.Name] = $prop.Value
    }
    return $ht
}
