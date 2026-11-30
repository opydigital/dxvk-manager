$script:I18nCache = @{}

function Get-CompatLanguage {
    [CmdletBinding()]
    param()

    if ([string]::IsNullOrWhiteSpace($script:CompatLanguage)) {
        $script:CompatLanguage = 'en-us'
    }
    return $script:CompatLanguage
}

function Set-CompatLanguage {
    [CmdletBinding(SupportsShouldProcess = $true)]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateSet('en-us', 'pt-br', 'es-es')]
        [string]$Language
    )

    $normalized = $Language.ToLowerInvariant()
    if ($PSCmdlet.ShouldProcess('CompatLanguage', ("Set language to {0}" -f $normalized))) {
        $script:CompatLanguage = $normalized
    }
    return $script:CompatLanguage
}

function Get-CompatLanguageTable {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Language
    )

    $lang = $Language.ToLowerInvariant()
    if ($script:I18nCache.ContainsKey($lang)) {
        return $script:I18nCache[$lang]
    }

    $i18nDir = Join-Path -Path (Join-Path -Path $script:ModuleRoot -ChildPath 'Data') -ChildPath 'i18n'
    $filePath = Join-Path -Path $i18nDir -ChildPath ($lang + '.json')
    if (-not (Test-Path -LiteralPath $filePath -PathType Leaf)) {
        $filePath = Join-Path -Path $i18nDir -ChildPath 'en-us.json'
    }

    $parsed = Get-Content -LiteralPath $filePath -Raw -Encoding UTF8 | ConvertFrom-Json
    $table = @{}
    if ($parsed -and $parsed.strings) {
        foreach ($prop in $parsed.strings.PSObject.Properties) {
            $table[$prop.Name] = [string]$prop.Value
        }
    }

    $script:I18nCache[$lang] = $table
    return $table
}

function Get-CompatText {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Key,

        [Parameter()]
        [object[]]$FormatArgs = @(),

        [Parameter()]
        [string]$Language
    )

    $targetLang = if (-not [string]::IsNullOrWhiteSpace($Language)) { $Language } else { Get-CompatLanguage }
    $table = Get-CompatLanguageTable -Language $targetLang
    $template = $null

    if ($table.ContainsKey($Key)) {
        $template = $table[$Key]
    }
    elseif ($targetLang -ne 'en-us') {
        $fallback = Get-CompatLanguageTable -Language 'en-us'
        if ($fallback.ContainsKey($Key)) {
            $template = $fallback[$Key]
        }
    }

    if ($null -eq $template) {
        return $Key
    }

    if ($FormatArgs -and $FormatArgs.Count -gt 0) {
        return ($template -f $FormatArgs)
    }

    return $template
}

function Select-CompatLanguagePrompt {
    [CmdletBinding()]
    param()

    $en = Get-CompatLanguageTable -Language 'en-us'
    Write-Information '' -InformationAction Continue
    Write-Information $en['lang_prompt_header'] -InformationAction Continue
    Write-Information $en['lang_prompt_opt1'] -InformationAction Continue
    Write-Information $en['lang_prompt_opt2'] -InformationAction Continue
    Write-Information $en['lang_prompt_opt3'] -InformationAction Continue

    $choice = Read-Host $en['lang_prompt_read']
    $selected = 'en-us'
    $normChoice = if ($choice) { $choice.Trim().ToLowerInvariant() } else { '' }
    if ($normChoice -eq '2' -or $normChoice -eq 'pt-br') {
        $selected = 'pt-br'
    }
    elseif ($normChoice -eq '3' -or $normChoice -eq 'es-es') {
        $selected = 'es-es'
    }

    [void](Set-CompatLanguage -Language $selected)
    return $selected
}
