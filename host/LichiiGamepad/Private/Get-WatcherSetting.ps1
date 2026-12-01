function Get-WatcherSetting {
    <#
    .SYNOPSIS
        Reads the watcher's settings from watcher.json.
    .DESCRIPTION
        Thin wrapper around ConvertFrom-WatcherConfig. Apollo's folder defaults to "Apollo" under Program Files.
    #>
    [CmdletBinding()]
    [OutputType([System.Collections.Specialized.OrderedDictionary])]
    param([Parameter(Mandatory)][string]$Path)

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        throw "Keine Einstellungen für den Wächter unter $Path. Zuerst Register-LichiiGamepadWatcher ausführen."
    }
    $json = [System.IO.File]::ReadAllText($Path)
    ConvertFrom-WatcherConfig -Json $json -ApolloPath (Join-Path $env:ProgramFiles 'Apollo')
}
