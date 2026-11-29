function Get-DllClassification {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$FilePath,

        [Parameter()]
        $SlotsData
    )

    if (-not $SlotsData) {
        $SlotsData = Get-CompatDataFile -FileName 'slots.json'
    }

    $fileName = (Split-Path -Path $FilePath -Leaf).ToLowerInvariant()
    $vi = $null
    try {
        $vi = [System.Diagnostics.FileVersionInfo]::GetVersionInfo($FilePath)
    }
    catch {
        $vi = $null
    }

    $prod = if ($vi -and $vi.ProductName) { $vi.ProductName } else { '' }
    $desc = if ($vi -and $vi.FileDescription) { $vi.FileDescription } else { '' }
    $comp = if ($vi -and $vi.CompanyName) { $vi.CompanyName } else { '' }
    $orig = if ($vi -and $vi.OriginalFilename) { $vi.OriginalFilename } else { '' }

    foreach ($sig in $SlotsData.signatures) {
        $matched = $false
        foreach ($p in $sig.productPatterns) {
            if ($prod -like ("*{0}*" -f $p)) { $matched = $true; break }
        }
        if (-not $matched) {
            foreach ($d in $sig.descriptionPatterns) {
                if ($desc -like ("*{0}*" -f $d)) { $matched = $true; break }
            }
        }
        if (-not $matched -and $sig.companyPatterns) {
            foreach ($c in $sig.companyPatterns) {
                if ($comp -like ("*{0}*" -f $c)) { $matched = $true; break }
            }
        }

        if ($matched) {
            return [PSCustomObject]@{
                OwnerId            = $sig.ownerId
                Classification     = $sig.classification
                ProtectedModLoader = [bool]$sig.protectedModLoader
                ProductName        = $prod
                FileDescription    = $desc
                CompanyName        = $comp
            }
        }
    }

    if ($comp -match 'Microsoft|Redistributable' -or $prod -match 'DirectX|Microsoft') {
        $cls = if ($fileName -eq 'd3d12core.dll') { 'redist' } else { 'original' }
        return [PSCustomObject]@{
            OwnerId            = 'game'
            Classification     = $cls
            ProtectedModLoader = $false
            ProductName        = $prod
            FileDescription    = $desc
            CompanyName        = $comp
        }
    }

    if (-not [string]::IsNullOrWhiteSpace($prod) -or -not [string]::IsNullOrWhiteSpace($desc) -or -not [string]::IsNullOrWhiteSpace($orig)) {
        return [PSCustomObject]@{
            OwnerId            = 'game'
            Classification     = 'original'
            ProtectedModLoader = $false
            ProductName        = $prod
            FileDescription    = $desc
            CompanyName        = $comp
        }
    }

    return [PSCustomObject]@{
        OwnerId            = 'unknown'
        Classification     = 'unknown'
        ProtectedModLoader = $false
        ProductName        = $prod
        FileDescription    = $desc
        CompanyName        = $comp
    }
}

function Get-GraphicDllInventory {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$GamePath,

        [Parameter()]
        [int]$MaxDepth = 5
    )

    $fp = Get-CompatDataFile -FileName 'fingerprints.json'
    $slotsData = Get-CompatDataFile -FileName 'slots.json'

    $trackedNames = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($d in $fp.graphicApiDlls) { [void]$trackedNames.Add($d) }
    foreach ($s in $slotsData.trackedSlots) { [void]$trackedNames.Add($s) }

    $ignoredDirs = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($ig in $fp.ignoredDirectories) { [void]$ignoredDirs.Add($ig) }

    $dlls = New-Object System.Collections.Generic.List[object]
    $allFiles = Get-ChildItem -LiteralPath $GamePath -Filter '*.dll' -Recurse -Depth $MaxDepth -File -ErrorAction SilentlyContinue

    foreach ($file in $allFiles) {
        if (-not $trackedNames.Contains($file.Name)) { continue }

        $rel = $file.FullName.Substring($GamePath.TrimEnd('\').Length).TrimStart('\')
        $parts = $rel -split '\\'
        $skip = $false
        for ($i = 0; $i -lt ($parts.Count - 1); $i++) {
            if ($ignoredDirs.Contains($parts[$i])) {
                $skip = $true
                break
            }
        }
        if ($skip) { continue }

        $pe = Get-PEArchitecture -Path $file.FullName
        $cls = Get-DllClassification -FilePath $file.FullName -SlotsData $slotsData
        $sha = Get-FileSha256 -Path $file.FullName

        [void]$dlls.Add([PSCustomObject]@{
            Name               = $file.Name
            FullName           = $file.FullName
            DirectoryName      = $file.DirectoryName
            RelativePath       = $rel
            Architecture       = $pe.Architecture
            Sha256             = $sha
            OwnerId            = $cls.OwnerId
            Classification     = $cls.Classification
            ProtectedModLoader = $cls.ProtectedModLoader
            ProductName        = $cls.ProductName
            FileDescription    = $cls.FileDescription
            CompanyName        = $cls.CompanyName
            IsGraphicDll       = ($fp.graphicApiDlls -contains $file.Name.ToLowerInvariant())
        })
    }

    return $dlls.ToArray()
}
