function Set-LichiiGamepadLanguage {
    <#
    .SYNOPSIS
        Chooses the language of all messages, of the setup and of the game picker (Spielauswahl): English or German.
    .DESCRIPTION
        Applies to this session at once. Saves the choice in language.txt for the setup, the shortcut that pairs the
        GamePad, and the watcher (Wächter), and renames that shortcut. A running watcher takes it over when it
        starts the next time. Without a choice everything is in English.
    .PARAMETER Language
        en or de.
    .PARAMETER DataPath
        The folder of the setup. Defaults to "$env:LOCALAPPDATA\LichiiGamepad".
    .EXAMPLE
        Set-LichiiGamepadLanguage -Language de
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Low')]
    param(
        [Parameter(Mandatory)][ValidateSet('en', 'de')][string]$Language,
        [string]$DataPath = (Join-Path $env:LOCALAPPDATA 'LichiiGamepad')
    )

    # ValidateSet ignores the case, the file does not.
    $Language = $Language.ToLowerInvariant()
    if (-not $PSCmdlet.ShouldProcess($DataPath, (Get-Text 'Save the language'))) { return }
    Set-TextLanguage -Language $Language
    Save-TextLanguage -Language $Language -DataPath $DataPath
    # Its name is a text too.
    $shortcut = Get-PairingShortcutPath
    foreach ($path in @(Get-PairingShortcutPath -Other)) {
        if (Test-Path -LiteralPath $path -PathType Leaf) { Move-Item -LiteralPath $path -Destination $shortcut -Force -ErrorAction Stop }
    }
    # The German text names German, so each language names itself.
    Write-Information -MessageData (Get-Text 'The language is English now. A running watcher takes it over when it starts the next time.') -InformationAction Continue
}
