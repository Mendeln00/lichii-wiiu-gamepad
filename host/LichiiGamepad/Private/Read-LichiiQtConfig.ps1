function Read-LichiiQtConfig {
    <#
    .SYNOPSIS
        Returns the text of qt-config.ini, which the module only reads. Thin file wrapper.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][string]$Path)

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        throw (Get-Text 'qt-config.ini was not found: {0}. Start Lichii once and close it, so that the file is created. Otherwise name -QtConfigPath.' $Path)
    }
    # .NET file APIs resolve relative paths against the process directory, not the PowerShell location.
    [System.IO.File]::ReadAllText((Resolve-Path -LiteralPath $Path).ProviderPath)
}
