function Find-ToffeeCli {
    <#
    .SYNOPSIS
        Returns the path of toffee-cli: the one the watcher starts, else toffee-cli.exe from PATH, else $null.
    .DESCRIPTION
        Thin wrapper. Register-LichiiGamepadWatcher looks in PATH the same way when it is given no path.
    .PARAMETER WatcherPath
        ToffeeCliPath from the watcher's settings, if there are any.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([string]$WatcherPath)

    if ($WatcherPath -and (Test-Path -LiteralPath $WatcherPath -PathType Leaf)) { return $WatcherPath }
    $found = Get-Command -Name 'toffee-cli.exe' -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($found) { return $found.Source }
    $null
}
