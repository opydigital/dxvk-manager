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
        [int]$MaxDepth = 5,

        [Parameter()]
        [switch]$Deep
    )

    $fp = Get-CompatDataFile -FileName 'fingerprints.json'
    $slotsData = Get-CompatDataFile -FileName 'slots.json'

    $trackedNames = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($d in $fp.graphicApiDlls) { [void]$trackedNames.Add($d) }
    foreach ($s in $slotsData.trackedSlots) { [void]$trackedNames.Add($s) }

    $ignoredDirs = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($ig in $fp.ignoredDirectories) { [void]$ignoredDirs.Add($ig) }
    foreach ($assetDir in @('StreamingAssets', 'Resources', 'Content', 'Paks', 'Movies', 'Audio', 'Textures', 'Managed', 'Mono', 'MonoBleedingEdge')) {
        [void]$ignoredDirs.Add($assetDir)
    }

    $candidateFiles = New-Object System.Collections.Generic.List[System.IO.FileInfo]
    $seenFiles = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)

    if (-not $Deep) {
        foreach ($relSub in $fp.fastPathDirectories) {
            $dirPath = if ($relSub -eq '.') { $GamePath } else { Join-Path -Path $GamePath -ChildPath $relSub }
            if (Test-Path -LiteralPath $dirPath -PathType Container) {
                try {
                    foreach ($fPath in [System.IO.Directory]::EnumerateFiles($dirPath, '*.dll')) {
                        $leaf = [System.IO.Path]::GetFileName($fPath)
                        if ($trackedNames.Contains($leaf) -and $seenFiles.Add($fPath)) {
                            [void]$candidateFiles.Add((Get-Item -LiteralPath $fPath))
                        }
                    }
                }
                catch {
                    Write-Verbose ("Failed to enumerate DLLs in '{0}'." -f $dirPath)
                }
            }
        }
    }
    else {
        $queue = New-Object 'System.Collections.Generic.Queue[object]'
        $queue.Enqueue([PSCustomObject]@{ Path = $GamePath; Depth = 0 })
        while ($queue.Count -gt 0) {
            $node = $queue.Dequeue()
            try {
                foreach ($fPath in [System.IO.Directory]::EnumerateFiles($node.Path, '*.dll')) {
                    $leaf = [System.IO.Path]::GetFileName($fPath)
                    if ($trackedNames.Contains($leaf) -and $seenFiles.Add($fPath)) {
                        [void]$candidateFiles.Add((Get-Item -LiteralPath $fPath))
                    }
                }
            }
            catch {
                Write-Verbose ("Failed to enumerate DLLs in '{0}'." -f $node.Path)
            }

            if ($node.Depth -lt $MaxDepth) {
                try {
                    foreach ($subDir in [System.IO.Directory]::EnumerateDirectories($node.Path)) {
                        $dirName = [System.IO.Path]::GetFileName($subDir)
                        if (-not $ignoredDirs.Contains($dirName) -and $dirName -notlike '*_Data') {
                            $queue.Enqueue([PSCustomObject]@{ Path = $subDir; Depth = ($node.Depth + 1) })
                        }
                    }
                }
                catch {
                    Write-Verbose ("Failed to enumerate subdirectories in '{0}'." -f $node.Path)
                }
            }
        }
    }

    $dlls = New-Object System.Collections.Generic.List[object]
    foreach ($file in $candidateFiles) {
        $rel = $file.FullName.Substring($GamePath.TrimEnd('\').Length).TrimStart('\')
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
