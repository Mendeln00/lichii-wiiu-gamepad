# Lichii adds these to its game list itself (qt_config.cpp L269-L279 at build-650). They are no folders.
$script:LichiiBuiltInGameDir = @('SDMC', 'UserNAND', 'SysNAND')

function Get-LichiiGameFolder {
    <#
    .SYNOPSIS
        Returns the games folders entered in Lichii, from the text of its qt-config.ini.
    .DESCRIPTION
        Pure function. Lichii keeps them in [UI] as an array: Paths\gamedirs\size, then for each entry
        Paths\gamedirs\<n>\path, counted from 1 (qt_config.cpp L257-L267,
        config.cpp BeginArray and SetArrayIndex at Lichii build-650). SDMC, UserNAND and SysNAND are skipped:
        Lichii adds them itself, and they are no folders.
        Lichii stores a path with forward slashes and drops every double quote when it reads it
        (ReadStringSetting). So does this function, and it returns the path with backslashes.
        Lichii's deep_scan ("Scan Subfolders") is left out: the setup always searches the subfolders, so no game is
        missing only because Lichii does not show it.
        Returns the paths in Lichii's order, each folder once.
    .PARAMETER QtConfig
        Text of qt-config.ini.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][AllowEmptyString()][string]$QtConfig)

    $ui = Get-ConfigValue -Table (ConvertFrom-LichiiConfig -Text $QtConfig) -Key 'UI'
    $size = 0
    if (-not [int]::TryParse([string](Get-ConfigValue -Table $ui -Key 'Paths\gamedirs\size' -Default '0'), [ref]$size)) { $size = 0 }

    $seen = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    for ($n = 1; $n -le $size; $n++) {
        $prefix = "Paths\gamedirs\$n\"
        $path = ([string](Get-ConfigValue -Table $ui -Key "$($prefix)path" -Default '')).Replace('"', '').Trim()
        if (-not $path -or $script:LichiiBuiltInGameDir -ccontains $path) { continue }
        $path = $path.Replace('/', '\')
        $key = $path
        if ($key.Length -gt 3) { $key = $key.TrimEnd('\') }
        if (-not $seen.Add($key)) { continue }
        $path
    }
}
