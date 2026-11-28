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
            throw 'Lichii läuft gerade und würde qt-config.ini beim Beenden überschreiben. Lichii zuerst beenden, dann erneut ausführen.'
        }
    }
    elseif (Get-Process -Name 'eden-cli' -ErrorAction SilentlyContinue) {
        throw 'eden-cli läuft gerade und würde die GamePad-Konfiguration beim Beenden überschreiben. Das Spiel am GamePad zuerst beenden, dann erneut ausführen.'
    }
}
