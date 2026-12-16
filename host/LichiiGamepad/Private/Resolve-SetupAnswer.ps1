function Format-GameProfileMenu {
    <#
    .SYNOPSIS
        Lists game profiles (Spielprofile) with a number each, for the choice of the game the watcher starts.
    .DESCRIPTION
        Pure function. One line per profile, the number right-aligned, counted from 1.
    .PARAMETER Name
        The names of the game profiles, in their order.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][AllowEmptyCollection()][string[]]$Name)

    $width = ([string]$Name.Count).Length
    $lines = for ($i = 0; $i -lt $Name.Count; $i++) { '  {0}  {1}' -f ([string]($i + 1)).PadLeft($width), $Name[$i] }
    $lines -join "`n"
}

function Resolve-GameProfileChoice {
    <#
    .SYNOPSIS
        Returns the name of the game profile (Spielprofil) whose number was answered, or $null.
    .DESCRIPTION
        Pure function. Takes a whole number from 1 to the count, spaces around it allowed.
    .PARAMETER Name
        The names of the game profiles, in the order of Format-GameProfileMenu.
    .PARAMETER Answer
        What was typed.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)][AllowEmptyCollection()][string[]]$Name,
        [AllowEmptyString()][string]$Answer = ''
    )

    $number = 0
    if (-not [int]::TryParse($Answer.Trim(), [System.Globalization.NumberStyles]::None, [cultureinfo]::InvariantCulture, [ref]$number)) { return $null }
    if ($number -lt 1 -or $number -gt $Name.Count) { return $null }
    $Name[$number - 1]
}

function ConvertFrom-YesNoAnswer {
    <#
    .SYNOPSIS
        Reads a yes or no: $true, $false, or $null when the answer is neither.
    .DESCRIPTION
        Pure function. Takes j, ja, y and yes, n, nein and no, in any case. An empty answer is the default.
    .PARAMETER Answer
        What was typed.
    .PARAMETER Default
        What an empty answer means.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [AllowEmptyString()][string]$Answer = '',
        [bool]$Default = $true
    )

    switch -Regex ($Answer.Trim()) {
        '^$' { return $Default }
        '^(j|ja|y|yes)$' { return $true }
        '^(n|nein|no)$' { return $false }
    }
    $null
}

function Resolve-LichiiPathAnswer {
    <#
    .SYNOPSIS
        Turns the answer to the question for lichii.exe into a path: the file itself, or lichii.exe in a folder.
    .DESCRIPTION
        Pure function. Drops spaces and the quotes that Explorer's "Copy as path" puts around a path. A path that
        does not end in .exe counts as Lichii's folder. Returns $null for an empty answer.
    .PARAMETER Answer
        What was typed.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([AllowEmptyString()][string]$Answer = '')

    $path = $Answer.Trim().Trim('"').Trim("'").Trim()
    if (-not $path) { return $null }
    # Not Join-Path: it fails on a drive that is not there, and the caller says what is missing.
    if ($path -notlike '*.exe') { $path = $path.TrimEnd('\', '/') + '\lichii.exe' }
    $path
}

function Read-SetupAnswer {
    <#
    .SYNOPSIS
        Asks a question in the console and returns the answer. Thin wrapper around Read-Host.
    .PARAMETER Prompt
        The question.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][string]$Prompt)

    [string](Read-Host -Prompt $Prompt)
}
