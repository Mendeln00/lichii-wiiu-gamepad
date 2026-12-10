function Get-GameDisplayName {
    <#
    .SYNOPSIS
        Returns the name of the game display (Spielanzeige) that the watcher (Wächter) gives toffee-cli.
    .DESCRIPTION
        Thin wrapper around Get-WatcherSetting. Without watcher.json, the name toffee-cli gets by default
        (Get-WatcherToffeeArgument). Nothing when the watcher streams a window. Throws when watcher.json
        cannot be read.
    .PARAMETER WatcherConfigPath
        The watcher.json that Register-LichiiGamepadWatcher wrote.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][string]$WatcherConfigPath)

    if (-not (Test-Path -LiteralPath $WatcherConfigPath -PathType Leaf)) { return $script:ToffeeGameDisplay }
    (Get-WatcherSetting -Path $WatcherConfigPath).GameDisplay
}
