# The language of all texts in this session, "en" or "de". $null until the first text, then the saved choice applies.
$script:TextLanguage = $null
# German by English, read with the first German text.
$script:GermanText = $null
$script:GermanTextPath = Join-Path (Split-Path -Parent $PSScriptRoot) 'texts.de.json'
$script:LanguageFileName = 'language.txt'

function Get-Text {
    <#
    .SYNOPSIS
        Returns a text for the user in the chosen language, with its values filled in.
    .DESCRIPTION
        The English text stands in the code and is the key of the German one in texts.de.json. A text without a
        translation stays English. The values follow the text and fill {0}, {1} and so on. Without values the text
        returns as it is, also with braces in it.
        A plain function, so $args keeps a list as one value.
    .PARAMETER Text
        The English text.
    .EXAMPLE
        Get-Text 'Port {0} is free.' $port
    #>
    param([string]$Text)

    if ((Get-TextLanguage) -eq 'de') {
        if ($null -eq $script:GermanText) { $script:GermanText = ConvertFrom-TextTable -Json ([System.IO.File]::ReadAllText($script:GermanTextPath)) }
        $german = $null
        if ($script:GermanText.TryGetValue($Text, [ref]$german)) { $Text = $german }
    }
    if ($args.Count -eq 0) { return $Text }
    # As a value in a double-quoted string: a list with spaces, a number without the format of the region.
    $value = @(foreach ($item in $args) { "$item" })
    [string]::Format([System.Globalization.CultureInfo]::InvariantCulture, $Text, [object[]]$value)
}

function ConvertFrom-TextTable {
    <#
    .SYNOPSIS
        Reads a table of translations: a JSON list of objects with "en" and "de".
    .DESCRIPTION
        Pure function. Returns a dictionary, German by English. It tells "Left" from "left", which a hashtable does
        not. Throws when an English text is in the list twice.
    .PARAMETER Json
        The text of the file.
    #>
    [CmdletBinding()]
    [OutputType([System.Collections.Generic.Dictionary[string, string]])]
    param([Parameter(Mandatory)][string]$Json)

    $table = New-Object 'System.Collections.Generic.Dictionary[string,string]' ([System.StringComparer]::Ordinal)
    # Windows PowerShell 5.1 hands on the whole list as one object.
    foreach ($pair in @(ConvertFrom-Json -InputObject $Json | ForEach-Object { $_ })) { $table.Add($pair.en, $pair.de) }
    , $table
}

function Get-TextLanguage {
    <#
    .SYNOPSIS
        Returns the language of the texts, "en" or "de": the one of this session, else the saved one, else English.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param()

    if (-not $script:TextLanguage) {
        $saved = Read-TextLanguage
        $script:TextLanguage = if ($saved) { $saved } else { 'en' }
    }
    $script:TextLanguage
}

function Set-TextLanguage {
    <#
    .SYNOPSIS
        Sets the language of the texts for this session only.
    .PARAMETER Language
        "en" or "de".
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Changes only this session.')]
    [CmdletBinding()]
    param([Parameter(Mandatory)][ValidateSet('en', 'de')][string]$Language)

    $script:TextLanguage = $Language
}

function Read-TextLanguage {
    <#
    .SYNOPSIS
        Reads the saved language, or returns nothing when none was chosen. Thin wrapper, read-only.
    .PARAMETER DataPath
        The folder of the setup.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([string]$DataPath = (Join-Path $env:LOCALAPPDATA 'LichiiGamepad'))

    $path = Join-Path $DataPath $script:LanguageFileName
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { return }
    # The language is no reason to stop anything: without a readable file it is English.
    try { $saved = [System.IO.File]::ReadAllText($path).Trim() }
    catch { return }
    if ($saved -cin 'en', 'de') { $saved }
}

function Save-TextLanguage {
    <#
    .SYNOPSIS
        Saves the language for the watcher, the shortcut that pairs the GamePad and later runs. Thin wrapper.
    .PARAMETER Language
        "en" or "de".
    .PARAMETER DataPath
        The folder of the setup.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Set-LichiiGamepadLanguage and the window of the setup ask before.')]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][ValidateSet('en', 'de')][string]$Language,
        [string]$DataPath = (Join-Path $env:LOCALAPPDATA 'LichiiGamepad')
    )

    $null = New-Item -ItemType Directory -Path $DataPath -Force
    [System.IO.File]::WriteAllText((Join-Path $DataPath $script:LanguageFileName), $Language)
}
