function Test-AgilitySdkPresence {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$TargetDir
    )

    $fp = Get-CompatDataFile -FileName 'fingerprints.json'
    foreach ($rel in $fp.agilitySdkIndicators.subPaths) {
        $p = Join-Path -Path $TargetDir -ChildPath $rel
        if (Test-Path -LiteralPath $p -PathType Leaf) {
            return [PSCustomObject]@{
                Detected = $true
                Path     = $p
            }
        }
    }

    return [PSCustomObject]@{
        Detected = $false
        Path     = $null
    }
}

function Resolve-CompatSlot {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$TargetDir,

        [Parameter(Mandatory = $true)]
        [string[]]$RequiredSlots,

        [Parameter(Mandatory = $true)]
        [string]$NewComponentId,

        [Parameter()]
        [ValidateSet('ask', 'replace', 'abort')]
        [string]$SlotConflict = 'ask',

        [Parameter()]
        [switch]$NonInteractive,

        [Parameter()]
        [switch]$Force
    )

    $slotsData = Get-CompatDataFile -FileName 'slots.json'
    $resolutions = New-Object System.Collections.Generic.List[object]

    foreach ($slotName in $RequiredSlots) {
        $slotPath = Join-Path -Path $TargetDir -ChildPath $slotName
        if (-not (Test-Path -LiteralPath $slotPath -PathType Leaf)) {
            [void]$resolutions.Add([PSCustomObject]@{
                Slot               = $slotName
                Path               = $slotPath
                Occupied           = $false
                CurrentOwner       = $null
                Classification     = 'free'
                Action             = 'install'
                ProtectedModLoader = $false
                ChainInfo          = $null
            })
            continue
        }

        $cls = Get-DllClassification -FilePath $slotPath -SlotsData $slotsData
        $owner = $cls.OwnerId

        if ($owner -eq $NewComponentId) {
            [void]$resolutions.Add([PSCustomObject]@{
                Slot               = $slotName
                Path               = $slotPath
                Occupied           = $true
                CurrentOwner       = $owner
                Classification     = $cls.Classification
                Action             = 'update'
                ProtectedModLoader = $cls.ProtectedModLoader
                ChainInfo          = $null
            })
            continue
        }

        # Verificar chain documentado e verificado
        $docChain = $slotsData.documentedChains | Where-Object {
            $_.slot -eq $slotName -and
            $_.verificationStatus -eq 'verified' -and
            (($_.outerComponent -eq $owner -and $_.innerComponent -eq $NewComponentId) -or
             ($_.outerComponent -eq $NewComponentId -and $_.innerComponent -eq $owner))
        } | Select-Object -First 1

        # Strict rule: protected mod loader is never overwritten without confirmation/Force
        if ($cls.ProtectedModLoader -and -not $Force) {
            if ($NonInteractive -or $SlotConflict -eq 'abort') {
                Invoke-CompatFailure -ExitCode 27 -Message ("Slot '{0}' is occupied by protected mod loader ('{1}'). Will not overwrite automatically." -f $slotName, $owner)
            }
        }

        if ($NonInteractive) {
            if ($SlotConflict -eq 'replace') {
                [void]$resolutions.Add([PSCustomObject]@{
                    Slot               = $slotName
                    Path               = $slotPath
                    Occupied           = $true
                    CurrentOwner       = $owner
                    Classification     = $cls.Classification
                    Action             = 'replace'
                    ProtectedModLoader = $cls.ProtectedModLoader
                    ChainInfo          = $null
                })
                continue
            }
            Invoke-CompatFailure -ExitCode 27 -Message ("Slot conflict on '{0}': occupied by '{1}' ({2}). Pass -SlotConflict replace or resolve interactively." -f $slotName, $owner, $cls.Classification)
        }

        if ($SlotConflict -eq 'abort') {
            Invoke-CompatFailure -ExitCode 27 -Message ("Slot conflict on '{0}' occupied by '{1}'." -f $slotName, $owner)
        }

        if ($SlotConflict -eq 'replace' -and (-not $cls.ProtectedModLoader -or $Force)) {
            [void]$resolutions.Add([PSCustomObject]@{
                Slot               = $slotName
                Path               = $slotPath
                Occupied           = $true
                CurrentOwner       = $owner
                Classification     = $cls.Classification
                Action             = 'replace'
                ProtectedModLoader = $cls.ProtectedModLoader
                ChainInfo          = $null
            })
            continue
        }

        # Interactive resolution
        Write-Warning ("Slot conflict on '{0}': occupied by '{1}' ({2})." -f $slotName, $owner, $cls.Classification)
        $optionsPrompt = if ($docChain) { '[C] Chain | [R] Replace with backup | [A] Abort' } else { '[R] Replace with backup | [A] Abort' }
        $choice = Read-Host ("Action for '{0}' ({1})" -f $slotName, $optionsPrompt)

        if ($docChain -and $choice -match '^(C|c)$') {
            [void]$resolutions.Add([PSCustomObject]@{
                Slot               = $slotName
                Path               = $slotPath
                Occupied           = $true
                CurrentOwner       = $owner
                Classification     = $cls.Classification
                Action             = 'chain'
                ProtectedModLoader = $cls.ProtectedModLoader
                ChainInfo          = $docChain
            })
        }
        elseif ($choice -match '^(R|r)$') {
            [void]$resolutions.Add([PSCustomObject]@{
                Slot               = $slotName
                Path               = $slotPath
                Occupied           = $true
                CurrentOwner       = $owner
                Classification     = $cls.Classification
                Action             = 'replace'
                ProtectedModLoader = $cls.ProtectedModLoader
                ChainInfo          = $null
            })
        }
        else {
            Invoke-CompatFailure -ExitCode 27 -Message ("Installation aborted due to conflict on slot '{0}'." -f $slotName)
        }
    }

    return $resolutions.ToArray()
}
