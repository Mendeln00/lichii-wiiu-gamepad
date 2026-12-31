function Assert-LichiiNotRunning {
    <#
    .SYNOPSIS
        Throws while the program that owns a config file runs: it writes the file back when it exits.
    .DESCRIPTION
        qt-config.ini belongs to Lichii (lichii.exe), the GamePad config to eden-cli.exe (ADR 0007).
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$ConfigPath)

    if (Test-QtConfigPath -Path $ConfigPath) {
        if (Get-Process -Name 'lichii' -ErrorAction SilentlyContinue) {
            throw (Get-Text 'Lichii is running and would overwrite qt-config.ini when it closes. Close Lichii first, then run this again.')
        }
    }
    elseif (Get-Process -Name 'eden-cli' -ErrorAction SilentlyContinue) {
        throw (Get-Text 'eden-cli is running and would overwrite the GamePad configuration when it ends. End the game on the GamePad first, then run this again.')
    }
}
