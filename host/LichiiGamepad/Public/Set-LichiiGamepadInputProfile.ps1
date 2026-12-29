function Set-LichiiGamepadInputProfile {
    <#
    .SYNOPSIS
        Creates Lichii's input profile for the GamePad and assigns it to player 1.
    .DESCRIPTION
        Writes the input profile config\input\<ProfileName>.ini into Lichii's folder, next to qt-config.ini,
        and sets player 1 in the GamePad config (ADR 0007) to the same mapping: the DSU pad of the bridge as
        Handheld, with Lichii's own mapping for UDP controllers (ConvertTo-LichiiInputProfile).
        Nothing needs to be mapped by hand. Lichii at the PC keeps its player 1; there the profile can be
        chosen under Controls > Player 1. eden-cli does not read the profile.
        Handheld is stored as Lichii's own window stores it: player_0_type=4 and player_0_connected=false,
        the mapping under player_8_ (the Handheld controller) with player_8_type=4 and
        player_8_connected=true. A game that runs in handheld mode must accept it; some refuse a Pro
        Controller (issue #105). Handheld needs handheld mode, so use_docked_mode=0 goes into [System].
        Creates the GamePad config first from qt-config.ini when it is missing; qt-config.ini is only read.
        Also sets microphone_volume=0 there, so a game on the GamePad does not record the PC's microphone.
        A stick calibration from Set-LichiiGamepadStickCalibration stays: it is read from player 1's
        mapping in the GamePad config, also from the Pro Controller of older versions, or else from the
        existing profile.
        Writes a timestamped backup of every file it changes. eden-cli must not be running: it rewrites
        the GamePad config when it exits.
    .PARAMETER LichiiConfigPath
        Path to the GamePad config. Defaults to "$env:LOCALAPPDATA\LichiiGamepad\lichii-gamepad.ini".
        A file named qt-config.ini is taken as Lichii's own config: it is written as before, without the
        microphone setting, the profile goes next to it, and Lichii must not be running. Lichii at the PC
        then runs in handheld mode too.
    .PARAMETER QtConfigPath
        Path to Lichii's qt-config.ini, whose folder gets the input profile.
        Defaults to "$env:APPDATA\lichii\config\qt-config.ini".
    .PARAMETER DsuServer
        DSU server of the bridge as "IPv4:port". It must be one of Lichii's udp_input_servers, as set by
        Set-LichiiGamepadLichiiConfig -DsuServer. Defaults to the first of them.
    .PARAMETER ProfileName
        Name of the input profile, without any of <>:;"/\|,.!?*. Names outside ASCII need Lichii build 453
        or later; older builds garble them (zortos293/Lichii#2661).
    .PARAMETER ButtonMap
        Replaces single buttons, see ConvertTo-LichiiInputProfile.
    .PARAMETER Force
        Overwrites a different input profile of the same name, after a backup.
    .EXAMPLE
        Set-LichiiGamepadInputProfile
    .EXAMPLE
        Set-LichiiGamepadInputProfile -DsuServer '192.168.0.50:26760' -WhatIf
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium')]
    param(
        [string]$LichiiConfigPath = (Join-Path $env:LOCALAPPDATA 'LichiiGamepad\lichii-gamepad.ini'),
        [string]$QtConfigPath = (Join-Path $env:APPDATA 'lichii\config\qt-config.ini'),
        [string]$DsuServer,
        [AllowEmptyString()][string]$ProfileName = 'WiiU GamePad',
        [hashtable]$ButtonMap = @{},
        [switch]$Force
    )

    Assert-LichiiProfileName -Name $ProfileName
    Assert-LichiiNotRunning -ConfigPath $LichiiConfigPath
    $config = Read-LichiiTargetConfig -Path $LichiiConfigPath -QtConfigPath $QtConfigPath
    $configFile = $config.Path
    $before = $config.Text

    # The profile belongs into Lichii's folder, also when the GamePad config is the target.
    $lichiiDir = Split-Path -Parent $configFile
    if (-not $config.IsQtConfig) {
        # Also a check that Lichii is there: without qt-config.ini the folder would be made up.
        $null = Read-LichiiQtConfig -Path $QtConfigPath
        $lichiiDir = Split-Path -Parent (Resolve-Path -LiteralPath $QtConfigPath).ProviderPath
    }

    # Lichii counts four pads per DSU server, in the order of udp_input_servers.
    $controls = Get-ConfigValue -Table (ConvertFrom-LichiiConfig -Text $before) -Key 'Controls'
    $setting = Get-LichiiSetting -Section $controls -Key 'udp_input_servers' -Default '127.0.0.1:26760'
    $servers = @($setting -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ })
    if (-not $DsuServer -and $servers.Count -gt 0) { $DsuServer = $servers[0] }
    $index = [array]::IndexOf($servers, $DsuServer)
    if ($index -lt 0) {
        throw (Get-Text 'Lichii does not ask the DSU server "{0}" (udp_input_servers: "{1}"). First run Set-LichiiGamepadLichiiConfig -DsuServer ''<address:port>'', then try again.' $DsuServer $setting)
    }
    $profileDir = Join-Path $lichiiDir 'input'
    $profileFile = Join-Path $profileDir "$ProfileName.ini"
    $profileExists = Test-Path -LiteralPath $profileFile
    $existing = $null
    if ($profileExists) {
        $existing = Get-ConfigValue -Table (ConvertFrom-LichiiConfig -Text ([System.IO.File]::ReadAllText($profileFile))) -Key 'Controls'
    }

    # A stick calibration (Set-LichiiGamepadStickCalibration) stays: from player 1's mapping as it lies
    # now, also as a Pro Controller under player_0_, else from the profile.
    $prefix = Get-LichiiPlayerOnePrefix -Section $controls
    $calibration = @{}
    foreach ($stick in 'lstick', 'rstick') {
        $found = Get-LichiiStickCalibration -Value (Get-LichiiSetting -Section $controls -Key "$prefix$stick" -Default '')
        if ($null -eq $found -or $found.Count -eq 0) {
            $found = Get-LichiiStickCalibration -Value (Get-LichiiSetting -Section $existing -Key $stick -Default '')
        }
        if ($null -ne $found -and $found.Count -gt 0) { $calibration[$stick] = $found }
    }
    $settings = ConvertTo-LichiiInputProfile -DsuServer $DsuServer -Pad ($index * 4) -ButtonMap $ButtonMap -StickCalibration $calibration

    # Lichii writes its own files with CRLF.
    $profileText = (Merge-LichiiConfig -Text '' -Section 'Controls' -Setting $settings).Replace("`n", "`r`n")
    $profileChanged = $true
    if ($profileExists) {
        $differs = @($settings.Keys | Where-Object { (Get-LichiiSetting -Section $existing -Key $_ -Default '') -cne $settings[$_] })
        if ($differs.Count -eq 0) {
            $profileChanged = $false
        }
        elseif (-not $Force) {
            throw (Get-Text 'There is another input profile "{0}" already: {1}. Overwrite it with -Force (with a backup) or choose another -ProfileName.' $ProfileName $profileFile)
        }
    }

    # Player 1 as Handheld: Lichii then plays the Handheld controller (player_8_) and leaves player 1
    # itself unconnected. The mapping of player_0_ stays as it is, as in Lichii's own window.
    $player = @{
        player_0_profile_name = $ProfileName
        player_0_type         = $script:HandheldControllerType
        player_0_connected    = 'false'
        player_8_type         = $script:HandheldControllerType
        player_8_connected    = 'true'
    }
    foreach ($key in $settings.Keys) { $player["player_8_$key"] = $settings[$key] }
    if (-not $config.IsQtConfig) { $player += $script:GamepadControlSetting }
    $after = Merge-LichiiConfig -Text $before -Section 'Controls' -Setting $player
    # Lichii takes a Handheld controller only in handheld mode. Its window switches there for a Handheld
    # player 1, and so does this command, also in qt-config.ini.
    $after = Merge-LichiiConfig -Text $after -Section 'System' -Setting $script:GamepadSystemSetting
    $configChanged = -not $config.Exists -or $after -cne $before

    if (-not $profileChanged -and -not $configChanged) {
        Write-Information -MessageData (Get-Text 'The input profile "{0}" is set up already and assigned to player 1.' $ProfileName) -InformationAction Continue
        return
    }

    $target = "$profileFile; $configFile"
    if ($PSCmdlet.ShouldProcess($target, (Get-Text 'Create input profile "{0}" and assign it to player 1 (with a backup)' $ProfileName))) {
        $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
        $backups = @()
        if ($profileChanged) {
            $backups += @(Save-LichiiConfigFile -Path $profileFile -Text $profileText -Stamp $stamp)
        }
        if ($configChanged) {
            $backups += @(Save-LichiiConfigFile -Path $configFile -Text $after -Stamp $stamp)
        }
        $backups = @($backups | Where-Object { $_ })
        $message = Get-Text 'Saved: input profile "{0}" for player 1.' $ProfileName
        if ($backups.Count -gt 0) { $message += " Backup: $($backups -join '; ')" }
        Write-Information -MessageData $message -InformationAction Continue
    }
}
