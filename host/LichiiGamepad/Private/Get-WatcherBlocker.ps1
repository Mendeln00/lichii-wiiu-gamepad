function Get-WatcherBlocker {
    <#
    .SYNOPSIS
        Returns the program that keeps the watcher from starting a game: lichii.exe, eden-cli or ''.
    .DESCRIPTION
        Thin wrapper. lichii.exe and eden-cli share the saves in nand, and eden-cli writes the GamePad config
        back when it ends (ADR 0007, Assert-LichiiNotRunning).
    .PARAMETER Except
        The process id of a game that has just ended. Windows may list it a moment longer.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([int]$Except = 0)

    if (Get-Process -Name 'lichii' -ErrorAction SilentlyContinue) { return 'lichii.exe' }
    if (Get-Process -Name 'eden-cli' -ErrorAction SilentlyContinue | Where-Object { $_.Id -ne $Except }) { return 'eden-cli' }
    ''
}
