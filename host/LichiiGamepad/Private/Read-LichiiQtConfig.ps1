function Read-LichiiQtConfig {
    <#
    .SYNOPSIS
        Returns the text of qt-config.ini, which the module only reads. Thin file wrapper.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][string]$Path)

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        throw "qt-config.ini wurde nicht gefunden: $Path. Lichii einmal starten und beenden, damit die Datei entsteht. Sonst -QtConfigPath angeben."
    }
    # .NET file APIs resolve relative paths against the process directory, not the PowerShell location.
    [System.IO.File]::ReadAllText((Resolve-Path -LiteralPath $Path).ProviderPath)
}
