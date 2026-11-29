function Select-CompatAdapter {
    <#
    .SYNOPSIS
        Seleciona o adaptador de GPU preferencial para configuracao por jogo.
    .DESCRIPTION
        Lista as GPUs detectadas e retorna parametros de filtro de dispositivo
        para DXVK, VKD3D-Proton e loader Vulkan sem alterar o sistema globalmente.
    .EXAMPLE
        Select-CompatAdapter -Gpu 0
    #>
    [CmdletBinding()]
    param(
        [Parameter()]
        [int]$Gpu = 0
    )

    $cap = Get-CompatCapability
    if (-not $cap.Gpus -or $cap.Gpus.Count -eq 0) {
        throw [System.InvalidOperationException]::new('No GPU detected via Win32_VideoController.')
    }

    if ($Gpu -lt 0 -or $Gpu -ge $cap.Gpus.Count) {
        throw [System.ArgumentOutOfRangeException]::new('Gpu', ("Invalid GPU index: {0}. Available: 0..{1}." -f $Gpu, ($cap.Gpus.Count - 1)))
    }

    $selected = $cap.Gpus[$Gpu]
    $envHints = @{
        DXVK_FILTER_DEVICE_NAME  = $selected.Name
        VKD3D_FILTER_DEVICE_NAME = $selected.Name
    }

    return [PSCustomObject]@{
        PSTypeName  = 'DXVKManager.AdapterSelection'
        Index       = $selected.Index
        Name        = $selected.Name
        Vendor      = $selected.Vendor
        VendorId    = $selected.VendorId
        DeviceId    = $selected.DeviceId
        IsHybrid    = $cap.IsHybrid
        EnvHints    = $envHints
    }
}
