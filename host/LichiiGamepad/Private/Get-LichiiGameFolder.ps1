# Lichii adds these to its game list itself (qt_config.cpp L269-L279 at build-650). They are no folders.
$script:LichiiBuiltInGameDir = @('SDMC', 'UserNAND', 'SysNAND')

function Get-LichiiGameFolder {
    <#
    .SYNOPSIS
        Returns the games folders entered in Lichii, from the text of its qt-config.ini.
    .DESCRIPTION
        Pure function. Lichii keeps them in [UI] as an array: Paths\gamedirs\size, then for each entry
        Paths\gamedirs\<n>\path and Paths\gamedirs\<n>\deep_scan, counted from 1 (qt_config.cpp L257-L267,
        config.cpp BeginArray and SetArrayIndex at Lichii build-650). SDMC, UserNAND and SysNAND are skipped:
        Lichii adds them itself, and they are no folders.
        Lichii stores a path with forward slashes and drops every double quote when it reads it
        (ReadStringSetting). So does this function, and it returns the path with backslashes.
        DeepScan is read as Lichii reads it (ReadBooleanSetting): false while "deep_scan\default" is true, else
        the value. Lichii then also searches the subfolders.
        Returns Path and DeepScan for each folder, in Lichii's order, each folder once.
    .PARAMETER QtConfig
        Text of qt-config.ini.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([Parameter(Mandatory)][AllowEmptyString()][string]$QtConfig)

    $ui = Get-ConfigValue -Table (ConvertFrom-LichiiConfig -Text $QtConfig) -Key 'UI'
    $size = 0
    if (-not [int]::TryParse([string](Get-ConfigValue -Table $ui -Key 'Paths\gamedirs\size' -Default '0'), [ref]$size)) { $size = 0 }

    # As SimpleIni's GetBoolValue: a value it does not know keeps the default.
    $readBool = {
        param([string]$Value, [bool]$Default)
        switch -Regex ($Value.Trim()) {
            '^(true|t|on|yes|y|1)$' { return $true }
            '^(false|f|off|no|n|0)$' { return $false }
        }
        $Default
    }

    $seen = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    for ($n = 1; $n -le $size; $n++) {
        $prefix = "Paths\gamedirs\$n\"
        $path = ([string](Get-ConfigValue -Table $ui -Key "$($prefix)path" -Default '')).Replace('"', '').Trim()
        if (-not $path -or $script:LichiiBuiltInGameDir -ccontains $path) { continue }
        $path = $path.Replace('/', '\')
        $key = $path
        if ($key.Length -gt 3) { $key = $key.TrimEnd('\') }
        if (-not $seen.Add($key)) { continue }

        $deepScan = $false
        if (-not (& $readBool ([string](Get-ConfigValue -Table $ui -Key "$($prefix)deep_scan\default" -Default '')) $false)) {
            $deepScan = & $readBool ([string](Get-ConfigValue -Table $ui -Key "$($prefix)deep_scan" -Default '')) $false
        }
        [pscustomobject][ordered]@{ Path = $path; DeepScan = $deepScan }
    }
}
