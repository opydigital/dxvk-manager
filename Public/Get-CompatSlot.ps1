function Get-CompatSlot {
    <#
    .SYNOPSIS
        Inventaria os slots de DLL ocupados e livres no diretorio-alvo do jogo.
    .DESCRIPTION
        Verifica os slots rastreados (dxgi, d3d9, d3d11, d3d12, ddraw, dsound,
        dinput8, winmm, opengl32, etc.) e classifica o dono atual de cada arquivo.
    .EXAMPLE
        Get-CompatSlot -GamePath "C:\Games\MyGame"
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$GamePath,

        [Parameter()]
        [string]$TargetDir
    )

    $safeGamePath = Test-SafeGamePath -GamePath $GamePath
    $dir = if ($TargetDir) { $TargetDir } else { $safeGamePath }
    if (-not (Test-Path -LiteralPath $dir -PathType Container)) {
        throw [System.IO.DirectoryNotFoundException]::new(("Diretorio-alvo nao encontrado: '{0}'." -f $dir))
    }

    $slotsData = Get-CompatDataFile -FileName 'slots.json'
    $results = New-Object System.Collections.Generic.List[object]

    foreach ($slot in $slotsData.trackedSlots) {
        $fullPath = Join-Path -Path $dir -ChildPath $slot
        if (Test-Path -LiteralPath $fullPath -PathType Leaf) {
            $cls = Get-DllClassification -FilePath $fullPath -SlotsData $slotsData
            $pe = Get-PEArchitecture -Path $fullPath
            $sha = Get-FileSha256 -Path $fullPath
            [void]$results.Add([PSCustomObject]@{
                PSTypeName         = 'DXVKManager.SlotInventory'
                Slot               = $slot
                Path               = $fullPath
                Occupied           = $true
                OwnerId            = $cls.OwnerId
                Classification     = $cls.Classification
                ProtectedModLoader = $cls.ProtectedModLoader
                Architecture       = $pe.Architecture
                Sha256             = $sha
            })
        }
        else {
            [void]$results.Add([PSCustomObject]@{
                PSTypeName         = 'DXVKManager.SlotInventory'
                Slot               = $slot
                Path               = $fullPath
                Occupied           = $false
                OwnerId            = $null
                Classification     = 'free'
                ProtectedModLoader = $false
                Architecture       = $null
                Sha256             = $null
            })
        }
    }

    return $results.ToArray()
}
