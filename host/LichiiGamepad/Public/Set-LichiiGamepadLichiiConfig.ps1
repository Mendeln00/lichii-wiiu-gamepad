function Set-LichiiGamepadLichiiConfig {
    <#
    .SYNOPSIS
        Sets up Lichii for the GamePad: DSU input from the bridge (ADR 0003) and, on request,
        a playback device of its own for the game audio (ADR 0004).
    .DESCRIPTION
        Writes into the GamePad config (ADR 0007) and creates it first from qt-config.ini when it is
        missing. qt-config.ini is only read, so Lichii at the PC keeps its settings.
        Sets enable_udp_controller, udp_input_servers and touch_device in the [Controls] section and, with
        -AudioDevice, output_device in [Audio], each with its Qt marker "\default=false". Also sets
        microphone_volume=0 in [Controls], so a game on the GamePad does not record the PC's microphone,
        and use_docked_mode=0 in [System], so the GamePad plays in handheld mode.
        Writes a timestamped backup first.
        eden-cli must not be running: it rewrites the GamePad config when it exits.
    .PARAMETER LichiiConfigPath
        Path to the GamePad config. Defaults to "$env:LOCALAPPDATA\LichiiGamepad\lichii-gamepad.ini".
        A file named qt-config.ini is taken as Lichii's own config: it is written as before, without the
        microphone and console mode settings, and Lichii must not be running.
    .PARAMETER QtConfigPath
        Path to Lichii's qt-config.ini, read when the GamePad config is still missing.
        Defaults to "$env:APPDATA\lichii\config\qt-config.ini".
    .PARAMETER DsuServer
        DSU server of the bridge as "IPv4:port", several separated by commas. Lichii connects to IPv4
        addresses only, so anything else is refused. Toffee listens on 127.0.0.1:26760 only.
    .PARAMETER TouchDevice
        Touch range the DSU server sends, as "min_x:..,min_y:..,max_x:..,max_y:..".
        Toffee scales touch to a DualShock 4 touch pad, 0-1919 by 0-941.
    .PARAMETER AudioDevice
        Playback device for the game audio, by the exact name Windows shows in its sound settings,
        e.g. "CABLE Input (VB-Audio Virtual Cable)". "auto" goes back to the default device.
        Left out, the audio output stays as it is. Set it only once the bridge records that device,
        otherwise the game is not audible anywhere.
    .EXAMPLE
        Set-LichiiGamepadLichiiConfig
    .EXAMPLE
        Set-LichiiGamepadLichiiConfig -AudioDevice 'CABLE Input (VB-Audio Virtual Cable)'
    .EXAMPLE
        Set-LichiiGamepadLichiiConfig -DsuServer '192.168.0.50:26760' -WhatIf
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium')]
    param(
        [string]$LichiiConfigPath = (Join-Path $env:LOCALAPPDATA 'LichiiGamepad\lichii-gamepad.ini'),
        [string]$QtConfigPath = (Join-Path $env:APPDATA 'lichii\config\qt-config.ini'),
        [string]$DsuServer = '127.0.0.1:26760',
        [string]$TouchDevice = 'min_x:0,min_y:0,max_x:1919,max_y:941',
        [ValidateNotNullOrEmpty()][string]$AudioDevice
    )

    # Throws for a server Lichii could not connect to, before anything is read or written.
    foreach ($server in ($DsuServer -split ',')) { $null = ConvertTo-DsuPadIdentifier -DsuServer $server }

    $dsu = @{
        enable_udp_controller = 'true'
        udp_input_servers     = $DsuServer
        touch_device          = $TouchDevice
    }

    Assert-LichiiNotRunning -ConfigPath $LichiiConfigPath
    $config = Read-LichiiTargetConfig -Path $LichiiConfigPath -QtConfigPath $QtConfigPath

    if ($AudioDevice -and $AudioDevice -ne 'auto') {
        # Lichii silently plays on the default device when no active device has exactly this name.
        try {
            $devices = @(Get-PlaybackDeviceName -ErrorAction Stop)
            if ($devices -cnotcontains $AudioDevice) {
                Write-Warning (Get-Text 'No active playback device is called exactly "{0}". Lichii then plays to the default device without a message. Active devices: {1}' $AudioDevice ($devices -join '; '))
            }
        }
        catch {
            Write-Warning (Get-Text 'The playback devices could not be read, "{0}" is unchecked: {1}' $AudioDevice $_)
        }
    }

    # Only Lichii's own window reads the per-game configs; eden-cli does not (ADR 0007).
    if ($AudioDevice -and $config.IsQtConfig) {
        $overrides = @(Get-LichiiGameAudioOverride -GameConfigs (Read-LichiiGameConfig -LichiiConfigPath $config.Path))
        if ($overrides.Count -gt 0) {
            $list = ($overrides | ForEach-Object { "$($_.TitleId): $($_.Device)" }) -join '; '
            Write-Warning (Get-Text 'These games set their audio device themselves and do not follow "{0}": {1}. {2}' $AudioDevice $list (Get-Text $script:GameAudioOverrideFix))
        }
    }

    $controls = $dsu
    if (-not $config.IsQtConfig) { $controls += $script:GamepadControlSetting }
    $after = Merge-LichiiConfig -Text $config.Text -Section 'Controls' -Setting $controls
    if (-not $config.IsQtConfig) {
        $after = Merge-LichiiConfig -Text $after -Section 'System' -Setting $script:GamepadSystemSetting
    }
    if ($AudioDevice) {
        $after = Merge-LichiiConfig -Text $after -Section 'Audio' -Setting @{ output_device = $AudioDevice }
    }

    $action = Get-Text 'Write the settings for the GamePad (with a backup)'
    if (-not $config.Exists) { $action = Get-Text 'Create the GamePad configuration and write the settings for the GamePad' }
    if ($config.Exists -and $after -ceq $config.Text) {
        Write-Information -MessageData (Get-Text 'Lichii is set that way already.') -InformationAction Continue
    }
    elseif ($PSCmdlet.ShouldProcess($config.Path, $action)) {
        $backup = Save-LichiiConfigFile -Path $config.Path -Text $after
        $message = Get-Text 'Saved: {0}.' $config.Path
        if ($backup) { $message += " Backup: $backup" }
        Write-Information -MessageData $message -InformationAction Continue
    }
}
