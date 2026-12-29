function Read-LichiiTargetConfig {
    <#
    .SYNOPSIS
        Reads the config file a setup command writes, building a missing GamePad config first.
    .DESCRIPTION
        Thin file wrapper; it writes nothing.
    .OUTPUTS
        Path: the full path. IsQtConfig: the target is Lichii's own qt-config.ini. Exists: the file is
        there. Text: its text, or for a missing GamePad config the one built from qt-config.ini.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][string]$QtConfigPath
    )

    $file = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Path)
    $isQtConfig = Test-QtConfigPath -Path $file
    $exists = Test-Path -LiteralPath $file -PathType Leaf
    if ($exists) {
        $text = [System.IO.File]::ReadAllText($file)
    }
    elseif ($isQtConfig) {
        throw (Get-Text 'qt-config.ini was not found: {0}. Start Lichii once and close it, so that the file is created. Otherwise name -LichiiConfigPath.' $file)
    }
    else {
        $text = ConvertTo-LichiiGamepadConfig -QtConfigText (Read-LichiiQtConfig -Path $QtConfigPath)
    }
    [pscustomobject]@{ Path = $file; IsQtConfig = $isQtConfig; Exists = $exists; Text = $text }
}
