function New-MockPEFile {
    [CmdletBinding(SupportsShouldProcess = $true)]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path,

        [Parameter()]
        [ValidateSet('x32', 'x64', 'ARM64')]
        [string]$Architecture = 'x64',

        [Parameter()]
        [string[]]$ImportedDlls = @(),

        [Parameter()]
        [switch]$DotNetAnyCpu,

        [Parameter()]
        [int]$SizeBytes = 4096
    )

    $dir = Split-Path -Path $Path -Parent
    if ($dir -and -not (Test-Path -LiteralPath $dir)) {
        New-Item -ItemType Directory -Path $dir -Force | Out-Null
    }

    $totalSize = [Math]::Max($SizeBytes, 2048)
    $buf = New-Object byte[] $totalSize

    # DOS Header: MZ + e_lfanew = 0x80
    $buf[0] = 0x4D
    $buf[1] = 0x5A
    [System.BitConverter]::GetBytes([uint32]0x80).CopyTo($buf, 0x3C)

    # PE Signature: PE\0\0 at 0x80
    $peOff = 0x80
    $buf[$peOff] = 0x50; $buf[$peOff + 1] = 0x45

    $machine = switch ($Architecture) {
        'x32'   { [uint16]0x014C }
        'x64'   { [uint16]0x8664 }
        'ARM64' { [uint16]0xAA64 }
    }
    $is64 = ($Architecture -ne 'x32')
    $optSize = if ($is64) { [uint16]240 } else { [uint16]224 }

    # COFF FileHeader
    [System.BitConverter]::GetBytes($machine).CopyTo($buf, $peOff + 4)
    [System.BitConverter]::GetBytes([uint16]1).CopyTo($buf, $peOff + 6)   # NumberOfSections = 1
    [System.BitConverter]::GetBytes($optSize).CopyTo($buf, $peOff + 20)   # SizeOfOptionalHeader

    # OptionalHeader
    $optOff = $peOff + 24
    $magic = if ($is64) { [uint16]0x020B } else { [uint16]0x010B }
    [System.BitConverter]::GetBytes($magic).CopyTo($buf, $optOff)

    $numRvaOff = if ($is64) { $optOff + 108 } else { $optOff + 92 }
    $dataDirOff = if ($is64) { $optOff + 112 } else { $optOff + 96 }
    [System.BitConverter]::GetBytes([uint32]16).CopyTo($buf, $numRvaOff)

    # Single section .rdata at VirtualAddress 0x1000, PointerToRawData 0x400, Size 0x400
    $secOff = $optOff + $optSize
    $secName = [System.Text.Encoding]::ASCII.GetBytes('.rdata')
    $secName.CopyTo($buf, $secOff)
    [System.BitConverter]::GetBytes([uint32]0x400).CopyTo($buf, $secOff + 8)   # VirtualSize
    [System.BitConverter]::GetBytes([uint32]0x1000).CopyTo($buf, $secOff + 12) # VirtualAddress
    [System.BitConverter]::GetBytes([uint32]0x400).CopyTo($buf, $secOff + 16)  # SizeOfRawData
    [System.BitConverter]::GetBytes([uint32]0x400).CopyTo($buf, $secOff + 20)  # PointerToRawData

    $rawCursor = 0x400
    $rvaBase = 0x1000

    # Write Import Directory Table if ImportedDlls specified
    if ($ImportedDlls -and $ImportedDlls.Count -gt 0) {
        $impDirRaw = $rawCursor
        $impDirRva = $rvaBase + ($impDirRaw - 0x400)
        $descCount = $ImportedDlls.Count + 1
        $strRaw = $impDirRaw + ($descCount * 20)

        for ($i = 0; $i -lt $ImportedDlls.Count; $i++) {
            $descPos = $impDirRaw + ($i * 20)
            $nameRva = $rvaBase + ($strRaw - 0x400)
            [System.BitConverter]::GetBytes([uint32]1).CopyTo($buf, $descPos)        # OriginalFirstThunk (non-zero)
            [System.BitConverter]::GetBytes([uint32]$nameRva).CopyTo($buf, $descPos + 12)

            $nameBytes = [System.Text.Encoding]::ASCII.GetBytes($ImportedDlls[$i] + "`0")
            $nameBytes.CopyTo($buf, $strRaw)
            $strRaw += $nameBytes.Length
        }

        [System.BitConverter]::GetBytes([uint32]$impDirRva).CopyTo($buf, $dataDirOff + 8)
        [System.BitConverter]::GetBytes([uint32]($descCount * 20)).CopyTo($buf, $dataDirOff + 12)
        $rawCursor = $strRaw + 16
    }

    if ($DotNetAnyCpu) {
        $clrRaw = $rawCursor
        $clrRva = $rvaBase + ($clrRaw - 0x400)
        [System.BitConverter]::GetBytes([uint32]72).CopyTo($buf, $clrRaw)        # cb
        [System.BitConverter]::GetBytes([uint32]1).CopyTo($buf, $clrRaw + 16)    # CorFlags (ILONLY, sem 32BITREQUIRED)
        [System.BitConverter]::GetBytes([uint32]$clrRva).CopyTo($buf, $dataDirOff + (14 * 8))
        [System.BitConverter]::GetBytes([uint32]72).CopyTo($buf, $dataDirOff + (14 * 8) + 4)
    }

    if ($PSCmdlet.ShouldProcess($Path, 'Create mock PE file')) {
        [System.IO.File]::WriteAllBytes($Path, $buf)
    }
    return $Path
}

function New-MockZipPackage {
    [CmdletBinding(SupportsShouldProcess = $true)]
    param(
        [Parameter(Mandatory = $true)]
        [string]$ZipPath,

        [Parameter()]
        [string[]]$X32Dlls = @('d3d9.dll', 'd3d11.dll', 'dxgi.dll'),

        [Parameter()]
        [string[]]$X64Dlls = @('d3d9.dll', 'd3d11.dll', 'dxgi.dll'),

        [Parameter()]
        [string]$DxvkConfContent
    )

    $stage = Join-Path -Path ([System.IO.Path]::GetTempPath()) -ChildPath ('dxvkmgr_testpkg_' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path (Join-Path $stage 'x32'), (Join-Path $stage 'x64') -Force | Out-Null

    try {
        foreach ($d in $X32Dlls) {
            [void](New-MockPEFile -Path (Join-Path (Join-Path $stage 'x32') $d) -Architecture 'x32')
        }
        foreach ($d in $X64Dlls) {
            [void](New-MockPEFile -Path (Join-Path (Join-Path $stage 'x64') $d) -Architecture 'x64')
        }
        if ($DxvkConfContent) {
            Set-Content -LiteralPath (Join-Path $stage 'dxvk.conf') -Value $DxvkConfContent -Encoding UTF8
        }

        if (Test-Path -LiteralPath $ZipPath) { Remove-Item -LiteralPath $ZipPath -Force }
        Add-Type -AssemblyName System.IO.Compression.FileSystem -ErrorAction SilentlyContinue
        if ($PSCmdlet.ShouldProcess($ZipPath, 'Create mock zip package')) {
            [System.IO.Compression.ZipFile]::CreateFromDirectory($stage, $ZipPath)
        }
        return $ZipPath
    }
    finally {
        if (Test-Path -LiteralPath $stage) {
            Remove-Item -LiteralPath $stage -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
}

function Get-CompatErrorExitCode {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        $ErrorRecord
    )

    if ($ErrorRecord -and $ErrorRecord.Exception -and $ErrorRecord.Exception.Data.Contains('CompatExitCode')) {
        return [int]$ErrorRecord.Exception.Data['CompatExitCode']
    }
    return $null
}

Export-ModuleMember -Function 'New-MockPEFile', 'New-MockZipPackage', 'Get-CompatErrorExitCode'
