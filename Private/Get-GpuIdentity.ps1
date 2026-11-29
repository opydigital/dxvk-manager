function Get-GpuIdentity {
    [CmdletBinding()]
    param()

    $gpuDb = Get-CompatDataFile -FileName 'gpu-db.json'
    $controllers = @()
    try {
        $controllers = Get-CimInstance -ClassName Win32_VideoController -ErrorAction Stop
    }
    catch {
        Write-Warning ("Falha ao consultar Win32_VideoController: {0}" -f $_.Exception.Message)
        $controllers = @()
    }

    $gpus = New-Object System.Collections.Generic.List[object]
    $idx = 0
    foreach ($ctrl in $controllers) {
        $pnp = [string]$ctrl.PNPDeviceID
        $venId = $null
        $devId = $null
        if ($pnp -match 'VEN_([0-9A-Fa-f]{4})') { $venId = $Matches[1].ToUpperInvariant() }
        if ($pnp -match 'DEV_([0-9A-Fa-f]{4})') { $devId = $Matches[1].ToUpperInvariant() }

        $vendorName = 'Unknown'
        if ($venId -and $gpuDb.vendors.PSObject.Properties[$venId]) {
            $vendorName = $gpuDb.vendors.PSObject.Properties[$venId].Value
        }

        $dbMatch = $null
        if ($venId -and $devId) {
            $dbMatch = $gpuDb.devices | Where-Object {
                $_.vendorId.ToUpperInvariant() -eq $venId -and $_.deviceId.ToUpperInvariant() -eq $devId
            } | Select-Object -First 1
        }

        $driverDate = $null
        $driverAgeDays = $null
        if ($ctrl.DriverDate) {
            try {
                $driverDate = [DateTime]$ctrl.DriverDate
                $driverAgeDays = [int]((Get-Date) - $driverDate).TotalDays
            }
            catch {
                $driverAgeDays = $null
            }
        }

        $isIntegrated = ($vendorName -eq 'Intel' -and $ctrl.Name -notmatch 'Arc') -or ($ctrl.Name -match 'Radeon\(TM\) Graphics|UHD|HD Graphics|Iris')

        [void]$gpus.Add([PSCustomObject]@{
            Index                = $idx
            Name                 = [string]$ctrl.Name
            VendorId             = $venId
            DeviceId             = $devId
            Vendor               = $vendorName
            DriverVersion        = [string]$ctrl.DriverVersion
            DriverDate           = if ($driverDate) { $driverDate.ToString('yyyy-MM-dd') } else { $null }
            DriverAgeDays        = $driverAgeDays
            Generation           = if ($dbMatch) { $dbMatch.generation } else { 'unknown' }
            WindowsVulkanCeiling = if ($dbMatch) { $dbMatch.windowsVulkanCeiling } else { 'unknown' }
            KnownNotes           = if ($dbMatch) { $dbMatch.notes } else { $null }
            IsIntegrated         = $isIntegrated
            PNPDeviceID          = $pnp
        })
        $idx++
    }

    return $gpus.ToArray()
}
