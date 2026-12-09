function Get-WatcherSetting {
    <#
    .SYNOPSIS
        Reads the watcher's settings from watcher.json.
    .DESCRIPTION
        Thin wrapper around ConvertFrom-WatcherConfig. The list of game profiles defaults to
        "$env:LOCALAPPDATA\LichiiGamepad\game-profiles.json".
    #>
    [CmdletBinding()]
    [OutputType([System.Collections.Specialized.OrderedDictionary])]
    param([Parameter(Mandatory)][string]$Path)

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        throw "Keine Einstellungen für den Wächter unter $Path. Zuerst Register-LichiiGamepadWatcher ausführen."
    }
    $json = [System.IO.File]::ReadAllText($Path)
    ConvertFrom-WatcherConfig -Json $json -GameProfilePath (Join-Path $env:LOCALAPPDATA 'LichiiGamepad\game-profiles.json')
}
