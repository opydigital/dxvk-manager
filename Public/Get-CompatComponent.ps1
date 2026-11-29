function Get-CompatComponent {
    <#
    .SYNOPSIS
        Lista os componentes disponiveis no catalogo verificado do DXVKManager.
    .DESCRIPTION
        Retorna entradas de Data\components.json com filtro opcional por categoria
        (-Kind) e status de verificacao/licenca/redistribuicao.
    .EXAMPLE
        Get-CompatComponent
    .EXAMPLE
        Get-CompatComponent -Kind audio
    #>
    [CmdletBinding()]
    param(
        [Parameter()]
        [ValidateSet('graphics', 'audio', 'input', 'presentation', 'tool')]
        [string]$Kind,

        [Parameter()]
        [switch]$List
    )

    $catalog = Get-CompatDataFile -FileName 'components.json'
    $items = @($catalog.components)
    if ($Kind) {
        $items = @($items | Where-Object { $_.kind -eq $Kind })
    }

    $output = foreach ($c in $items) {
        [PSCustomObject]@{
            PSTypeName         = 'DXVKManager.ComponentInfo'
            id                 = $c.id
            name               = $c.name
            kind               = $c.kind
            translates         = $c.translates
            targetApi          = $c.targetApi
            official           = [bool]$c.official
            license            = $c.license
            redistributable    = [bool]$c.redistributable
            sourceType         = $c.sourceType
            repo               = $c.repo
            verificationStatus = $c.verificationStatus
            verifiedAt         = $c.verifiedAt
            sourceUrl          = $c.sourceUrl
            raw                = $c
        }
    }

    if ($List) {
        return ($output | Select-Object id, name, kind, targetApi, license, redistributable, official, verificationStatus)
    }

    return @($output)
}
