function Convert-RvaToFileOffset {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [uint32]$Rva,

        [Parameter(Mandatory = $true)]
        [object[]]$Sections
    )

    foreach ($sec in $Sections) {
        $start = $sec.VirtualAddress
        $size = [Math]::Max($sec.VirtualSize, $sec.SizeOfRawData)
        $end = $start + $size
        if ($Rva -ge $start -and $Rva -lt $end) {
            return ($Rva - $start + $sec.PointerToRawData)
        }
    }
    return $null
}

function Read-AsciiNullTerminated {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [System.IO.BinaryReader]$Reader,

        [Parameter(Mandatory = $true)]
        [int64]$Offset,

        [Parameter()]
        [int]$MaxLength = 260
    )

    if ($Offset -lt 0 -or $Offset -ge $Reader.BaseStream.Length) {
        return $null
    }

    $Reader.BaseStream.Position = $Offset
    $bytes = New-Object System.Collections.Generic.List[byte]
    for ($i = 0; $i -lt $MaxLength; $i++) {
        if ($Reader.BaseStream.Position -ge $Reader.BaseStream.Length) { break }
        $b = $Reader.ReadByte()
        if ($b -eq 0) { break }
        [void]$bytes.Add($b)
    }

    if ($bytes.Count -eq 0) { return $null }
    return [System.Text.Encoding]::ASCII.GetString($bytes.ToArray())
}

function Get-PEArchitecture {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path,

        [Parameter()]
        [switch]$IncludeImports
    )

    $result = [PSCustomObject]@{
        Path               = $Path
        IsValidPE          = $false
        Machine            = 0
        Architecture       = 'unknown'
        IsDotNet           = $false
        Is32BitRequired    = $false
        IsAnyCpu           = $false
        ImportedDlls       = @()
        DetectedGraphicApi = @()
    }

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        return $result
    }

    $knownGraphicDlls = @{
        'd3d8.dll'    = 'd3d8'
        'd3d9.dll'    = 'd3d9'
        'd3d10.dll'   = 'd3d10'
        'd3d10_1.dll' = 'd3d10'
        'd3d11.dll'   = 'd3d11'
        'd3d12.dll'   = 'd3d12'
        'ddraw.dll'   = 'ddraw'
        'dxgi.dll'    = 'dxgi'
        'opengl32.dll'= 'opengl'
        'glide.dll'   = 'glide'
        'glide2x.dll' = 'glide'
        'glide3x.dll' = 'glide'
    }

    $fs = $null
    $br = $null
    try {
        $fs = [System.IO.File]::Open($Path, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]::ReadWrite)
        if ($fs.Length -lt 64) { return $result }
        $br = New-Object System.IO.BinaryReader($fs)

        # DOS MZ signature
        $mz = $br.ReadUInt16()
        if ($mz -ne 0x5A4D) { return $result }

        $fs.Position = 0x3C
        $eLfanew = $br.ReadUInt32()
        if ($eLfanew -lt 64 -or ($eLfanew + 24) -gt $fs.Length) { return $result }

        $fs.Position = $eLfanew
        $peSig = $br.ReadUInt32()
        if ($peSig -ne 0x00004550) { return $result }

        $machine = $br.ReadUInt16()
        $numberOfSections = $br.ReadUInt16()
        [void]$br.ReadUInt32() # TimeDateStamp
        [void]$br.ReadUInt32() # PointerToSymbolTable
        [void]$br.ReadUInt32() # NumberOfSymbols
        $sizeOfOptionalHeader = $br.ReadUInt16()
        [void]$br.ReadUInt16() # Characteristics

        $result.IsValidPE = $true
        $result.Machine = $machine

        switch ($machine) {
            0x014C { $result.Architecture = 'x32' }
            0x8664 { $result.Architecture = 'x64' }
            0xAA64 { $result.Architecture = 'ARM64' }
            default { $result.Architecture = 'unknown' }
        }

        $optStart = $fs.Position
        if ($sizeOfOptionalHeader -ge 96 -and ($optStart + $sizeOfOptionalHeader) -le $fs.Length) {
            $optMagic = $br.ReadUInt16()
            $isPe32Plus = ($optMagic -eq 0x020B)
            $dataDirOffset = if ($isPe32Plus) { $optStart + 112 } else { $optStart + 96 }
            $numRvaOffset = if ($isPe32Plus) { $optStart + 108 } else { $optStart + 92 }

            $numDataDirs = 0
            if (($numRvaOffset + 4) -le ($optStart + $sizeOfOptionalHeader)) {
                $fs.Position = $numRvaOffset
                $numDataDirs = [Math]::Min($br.ReadUInt32(), 16)
            }

            $secTableOffset = $optStart + $sizeOfOptionalHeader
            $sections = @()
            if ($numberOfSections -gt 0 -and ($secTableOffset + ($numberOfSections * 40)) -le $fs.Length) {
                $fs.Position = $secTableOffset
                for ($s = 0; $s -lt $numberOfSections; $s++) {
                    [void]$br.ReadBytes(8)
                    $vSize = $br.ReadUInt32()
                    $vAddr = $br.ReadUInt32()
                    $rawSize = $br.ReadUInt32()
                    $rawPtr = $br.ReadUInt32()
                    [void]$br.ReadBytes(16)
                    $sections += [PSCustomObject]@{
                        VirtualSize      = $vSize
                        VirtualAddress   = $vAddr
                        SizeOfRawData    = $rawSize
                        PointerToRawData = $rawPtr
                    }
                }
            }

            # Check CLR header (DataDirectory[14])
            if ($numDataDirs -gt 14 -and $sections.Count -gt 0) {
                $clrDirPos = $dataDirOffset + (14 * 8)
                if (($clrDirPos + 8) -le ($optStart + $sizeOfOptionalHeader)) {
                    $fs.Position = $clrDirPos
                    $clrRva = $br.ReadUInt32()
                    $clrSize = $br.ReadUInt32()
                    if ($clrRva -gt 0 -and $clrSize -ge 16) {
                        $result.IsDotNet = $true
                        $clrOffset = Convert-RvaToFileOffset -Rva $clrRva -Sections $sections
                        if ($null -ne $clrOffset -and ($clrOffset + 20) -le $fs.Length) {
                            $fs.Position = $clrOffset + 16
                            $corFlags = $br.ReadUInt32()
                            $req32 = (($corFlags -band 0x00000002) -ne 0)
                            $result.Is32BitRequired = $req32
                            if ($result.Architecture -eq 'x32' -and -not $req32) {
                                $result.IsAnyCpu = $true
                            }
                        }
                    }
                }
            }

            # Parse Import Directory Table (DataDirectory[1])
            if ($IncludeImports -and $numDataDirs -gt 1 -and $sections.Count -gt 0) {
                $impDirPos = $dataDirOffset + (1 * 8)
                if (($impDirPos + 8) -le ($optStart + $sizeOfOptionalHeader)) {
                    $fs.Position = $impDirPos
                    $impRva = $br.ReadUInt32()
                    $impSize = $br.ReadUInt32()
                    $imports = New-Object System.Collections.Generic.List[string]
                    if ($impRva -gt 0 -and $impSize -ge 20) {
                        $impOffset = Convert-RvaToFileOffset -Rva $impRva -Sections $sections
                        if ($null -ne $impOffset) {
                            $idx = 0
                            while (($impOffset + ($idx * 20) + 20) -le $fs.Length) {
                                $fs.Position = $impOffset + ($idx * 20)
                                $origFirstThunk = $br.ReadUInt32()
                                $timeStamp = $br.ReadUInt32()
                                $fwdChain = $br.ReadUInt32()
                                $nameRva = $br.ReadUInt32()
                                $firstThunk = $br.ReadUInt32()

                                if ($origFirstThunk -eq 0 -and $timeStamp -eq 0 -and $fwdChain -eq 0 -and $nameRva -eq 0 -and $firstThunk -eq 0) {
                                    break
                                }

                                if ($nameRva -gt 0) {
                                    $nameOff = Convert-RvaToFileOffset -Rva $nameRva -Sections $sections
                                    if ($null -ne $nameOff) {
                                        $dllName = Read-AsciiNullTerminated -Reader $br -Offset $nameOff
                                        if (-not [string]::IsNullOrWhiteSpace($dllName)) {
                                            $lowerName = $dllName.ToLowerInvariant()
                                            if (-not $imports.Contains($lowerName)) {
                                                [void]$imports.Add($lowerName)
                                            }
                                        }
                                    }
                                }
                                $idx++
                                if ($idx -gt 512) { break }
                            }
                        }
                    }

                    $result.ImportedDlls = $imports.ToArray()
                    $apis = New-Object System.Collections.Generic.List[string]
                    foreach ($imp in $result.ImportedDlls) {
                        if ($knownGraphicDlls.ContainsKey($imp)) {
                            $apiName = $knownGraphicDlls[$imp]
                            if (-not $apis.Contains($apiName)) {
                                [void]$apis.Add($apiName)
                            }
                        }
                    }
                    $result.DetectedGraphicApi = $apis.ToArray()
                }
            }
        }
    }
    catch {
        Write-Verbose ("Falha ao ler PE '{0}': {1}" -f $Path, $_.Exception.Message)
    }
    finally {
        if ($br) { $br.Dispose() }
        if ($fs) { $fs.Dispose() }
    }

    return $result
}
