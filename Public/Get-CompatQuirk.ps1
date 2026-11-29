function Get-CompatQuirk {
    <#
    .SYNOPSIS
        Busca quirks declarativos aplicaveis ao jogo em Data\quirks.
    .DESCRIPTION
        Compara SHA256 do executavel e metadados ProductName/CompanyName
        contra Data\quirks\*.json. Rejeita automaticamente qualquer quirk
        que contenha campos ou valores executaveis.
    .EXAMPLE
        Get-CompatQuirk -GamePath "C:\Games\MyGame"
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$GamePath
    )

    $safeGamePath = Test-SafeGamePath -GamePath $GamePath
    $discovery = Find-CompatGameTarget -GamePath $safeGamePath -ListOnly
    $quirksDir = Join-Path -Path (Join-Path -Path $script:ModuleRoot -ChildPath 'Data') -ChildPath 'quirks'
    if (-not (Test-Path -LiteralPath $quirksDir -PathType Container)) {
        return @()
    }

    $matchesFound = New-Object System.Collections.Generic.List[object]
    $qFiles = Get-ChildItem -LiteralPath $quirksDir -Filter '*.json' -File -ErrorAction SilentlyContinue

    foreach ($qf in $qFiles) {
        if ($qf.Name -eq 'schema.example.json') { continue }
        try {
            $qObj = Get-Content -LiteralPath $qf.FullName -Raw -Encoding UTF8 | ConvertFrom-Json
            $val = Test-CompatQuirkSchema -QuirkObject $qObj
            if (-not $val.IsValid) {
                Write-Warning ("Quirk '{0}' rejeitado: {1}" -f $qf.Name, $val.Reason)
                continue
            }

            $matched = $false
            foreach ($cand in $discovery.Candidates) {
                $exeSha = Get-FileSha256 -Path $cand.ExePath
                if ($qObj.match.exeSha256 -and ($qObj.match.exeSha256 -contains $exeSha)) {
                    $matched = $true
                    break
                }
                if ($qObj.match.productName -and $cand.ProductName -and ($cand.ProductName -like $qObj.match.productName)) {
                    if (-not $qObj.match.companyName -or ($cand.CompanyName -like $qObj.match.companyName)) {
                        $matched = $true
                        break
                    }
                }
            }

            if ($matched) {
                [void]$matchesFound.Add([PSCustomObject]@{
                    PSTypeName = 'DXVKManager.QuirkMatch'
                    Id         = $qObj.id
                    FilePath   = $qf.FullName
                    Quirk      = $qObj
                })
            }
        }
        catch {
            Write-Warning ("Falha ao ler quirk '{0}': {1}" -f $qf.Name, $_.Exception.Message)
        }
    }

    return $matchesFound.ToArray()
}
