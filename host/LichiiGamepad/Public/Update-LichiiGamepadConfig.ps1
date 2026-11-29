function Update-LichiiGamepadConfig {
    <#
    .SYNOPSIS
        Creates the GamePad config, or takes over qt-config.ini's sections into it again (ADR 0007).
    .DESCRIPTION
        The GamePad config holds Lichii's settings for playing on the GamePad, which eden-cli.exe reads with
        --config. Run this after changing graphics, language or add-ons in Lichii. It takes over every
        section of qt-config.ini except [UI] and [Controls]; the GamePad config keeps its own [Controls]
        (DSU, player 1) and output_device in [Audio], and it mutes the PC's microphone
        (ConvertTo-LichiiGamepadConfig).
        qt-config.ini is only read. Writes a timestamped backup of the GamePad config first.
        eden-cli must not be running: it rewrites the GamePad config when it exits.
    .PARAMETER LichiiConfigPath
        Path to the GamePad config. Defaults to "$env:LOCALAPPDATA\LichiiGamepad\lichii-gamepad.ini".
    .PARAMETER QtConfigPath
        Path to Lichii's qt-config.ini. Defaults to "$env:APPDATA\lichii\config\qt-config.ini".
    .EXAMPLE
        Update-LichiiGamepadConfig
    .EXAMPLE
        Update-LichiiGamepadConfig -WhatIf
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium')]
    param(
        [string]$LichiiConfigPath = (Join-Path $env:LOCALAPPDATA 'LichiiGamepad\lichii-gamepad.ini'),
        [string]$QtConfigPath = (Join-Path $env:APPDATA 'lichii\config\qt-config.ini')
    )

    $configFile = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($LichiiConfigPath)
    if (Test-QtConfigPath -Path $configFile) {
        throw "Das ist Lichiis eigene qt-config.ini, keine GamePad-Konfiguration: $configFile. Sie wird nur gelesen."
    }
    Assert-LichiiNotRunning -ConfigPath $configFile
    $qtText = Read-LichiiQtConfig -Path $QtConfigPath

    $before = ''
    $exists = Test-Path -LiteralPath $configFile
    if ($exists) { $before = [System.IO.File]::ReadAllText($configFile) }
    $after = ConvertTo-LichiiGamepadConfig -QtConfigText $qtText -CurrentText $before

    if ($exists -and $after -ceq $before) {
        Write-Information -MessageData 'Die GamePad-Konfiguration ist bereits aktuell.' -InformationAction Continue
        return
    }
    $action = 'GamePad-Konfiguration aus qt-config.ini anlegen'
    if ($exists) { $action = 'Abschnitte aus qt-config.ini neu übernehmen (mit Backup)' }
    if ($PSCmdlet.ShouldProcess($configFile, $action)) {
        $backup = Save-LichiiConfigFile -Path $configFile -Text $after
        $message = "Gespeichert: $configFile."
        if ($backup) { $message += " Backup: $backup" }
        Write-Information -MessageData $message -InformationAction Continue
    }
}
