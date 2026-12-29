function Set-LichiiGamepadStickCalibration {
    <#
    .SYNOPSIS
        Measures the sticks of the GamePad and sets centre, deadzone and range for player 1.
    .DESCRIPTION
        Asks the bridge for the GamePad's sticks over DSU, as Lichii does, and guides through three steps:
        the GamePad lies still for 3 s; both sticks are pressed to the stop and released in all 8
        directions, in two rounds; then it shows centre, deadzone, range and return error of each stick,
        old and new, and saves them with a backup. About half a minute.
        Older sticks do not spring back exactly to the centre, and where they stop depends on the edge
        they are released from. The deadzone has to hold every one of these rest positions, so the
        command releases from every direction, twice.
        The values go into the stick entries of player 1 in the GamePad config and of the input profile
        (deadzone, range, offset_x, offset_y), where Lichii keeps them itself. For player 1 as Handheld
        these are the entries of the Handheld controller (player_8_). Set-LichiiGamepadInputProfile
        keeps them. The deadzone is a circle, one per stick, as in Lichii.
        Needs: the bridge runs, the GamePad is connected, the bridge sends the sticks without its own
        deadzone (Toffee 0.2.0 or later), player 1 is on the DSU pad (Set-LichiiGamepadInputProfile),
        and eden-cli does not run. The calibration belongs to one GamePad; measure again for another one,
        or when the drift grows.
    .PARAMETER LichiiConfigPath
        Path to the GamePad config. Defaults to "$env:LOCALAPPDATA\LichiiGamepad\lichii-gamepad.ini".
        A file named qt-config.ini is taken as Lichii's own config.
    .PARAMETER QtConfigPath
        Path to Lichii's qt-config.ini, whose folder holds the input profile.
        Defaults to "$env:APPDATA\lichii\config\qt-config.ini".
    .PARAMETER Reset
        Removes the calibration, so Lichii's defaults apply again: deadzone 15 %, range 0.95, no offset.
        Measures nothing.
    .PARAMETER Rounds
        Rounds through the 8 directions. More rounds catch more rest positions of a worn stick.
    .EXAMPLE
        Set-LichiiGamepadStickCalibration
    .EXAMPLE
        Set-LichiiGamepadStickCalibration -WhatIf
    .EXAMPLE
        Set-LichiiGamepadStickCalibration -Reset
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium')]
    param(
        [string]$LichiiConfigPath = (Join-Path $env:LOCALAPPDATA 'LichiiGamepad\lichii-gamepad.ini'),
        [string]$QtConfigPath = (Join-Path $env:APPDATA 'lichii\config\qt-config.ini'),
        [switch]$Reset,
        [ValidateRange(1, 10)][int]$Rounds = 2
    )

    $limit = $script:StickCalibrationLimit
    Assert-LichiiNotRunning -ConfigPath $LichiiConfigPath
    $config = Read-LichiiTargetConfig -Path $LichiiConfigPath -QtConfigPath $QtConfigPath
    $controls = Get-ConfigValue -Table (ConvertFrom-LichiiConfig -Text $config.Text) -Key 'Controls'

    # Player 1 must be on the DSU pad, otherwise there is nothing to calibrate. As Handheld its mapping
    # lies under player_8_, as a Pro Controller of older versions under player_0_.
    $prefix = Get-LichiiPlayerOnePrefix -Section $controls
    $sticks = [ordered]@{ lstick = 'Left'; rstick = 'Right' }
    $entry = @{}
    $current = @{}
    foreach ($key in $sticks.Keys) {
        $entry[$key] = Get-LichiiSetting -Section $controls -Key "$prefix$key" -Default ''
        $current[$key] = Get-LichiiStickCalibration -Value $entry[$key]
        if ($null -eq $current[$key]) {
            throw (Get-Text 'Player 1 does not use the DSU pad of the bridge for the sticks. First run Set-LichiiGamepadLichiiConfig and Set-LichiiGamepadInputProfile, then try again.')
        }
    }

    # The input profile lies in Lichii's folder; it is updated when it is there.
    $profileFile = $null
    $profileText = $null
    $profileName = Get-LichiiSetting -Section $controls -Key 'player_0_profile_name' -Default ''
    $lichiiDir = $null
    if ($config.IsQtConfig) { $lichiiDir = Split-Path -Parent $config.Path }
    elseif (Test-Path -LiteralPath $QtConfigPath -PathType Leaf) { $lichiiDir = Split-Path -Parent (Resolve-Path -LiteralPath $QtConfigPath).ProviderPath }
    if ($lichiiDir -and $profileName) {
        $candidate = Join-Path $lichiiDir "input\$profileName.ini"
        if (Test-Path -LiteralPath $candidate -PathType Leaf) {
            $profileFile = $candidate
            $profileText = [System.IO.File]::ReadAllText($candidate)
        }
    }

    $new = @{ lstick = $null; rstick = $null }
    $measured = @{}
    $run = $null
    if (-not $Reset) {
        # Lichii counts four pads per DSU server, in the order of udp_input_servers.
        $pad = 0
        foreach ($part in ($entry['lstick'] -split ',')) {
            if ($part -match '^pad:(\d+)$') { $pad = [int]$Matches[1] }
        }
        $setting = Get-LichiiSetting -Section $controls -Key 'udp_input_servers' -Default '127.0.0.1:26760'
        $servers = @($setting -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ })
        $serverIndex = [int][Math]::Floor($pad / 4)
        if ($serverIndex -ge $servers.Count) {
            throw (Get-Text 'Player 1 uses pad {0}, but udp_input_servers names only {1} DSU servers ("{2}"). Run Set-LichiiGamepadInputProfile again.' $pad $servers.Count $setting)
        }

        $run = Measure-GamepadStick -DsuServer $servers[$serverIndex] -Slot ($pad % 4) -Rounds $Rounds
        foreach ($key in $sticks.Keys) {
            $stick = $run.Sticks[$sticks[$key]]
            $measured[$key] = ConvertTo-LichiiStickCalibration -Rest $stick.Rest.ToArray() -Press $stick.Press.ToArray()
            $new[$key] = $measured[$key]
        }
    }

    # Old and new values, each stick with Lichii's defaults for what it does not set.
    Write-Information -MessageData (Get-Text 'Step 3 of 3: Result, old and new values.') -InformationAction Continue
    $percent = { param([double]$Value) '{0:N1} %' -f ($Value * 100) }
    $centre = { param($Calibration) 'x {0:+0.0;-0.0;0.0} %, y {1:+0.0;-0.0;0.0} %' -f (-100 * $Calibration.OffsetX), (-100 * $Calibration.OffsetY) }
    $row = { param($Stick, $Value, $Old, $New) [pscustomobject][ordered]@{ (Get-Text 'Stick') = $Stick; (Get-Text 'Value') = $Value; (Get-Text 'Old') = $Old; (Get-Text 'New') = $New } }
    $rows = foreach ($key in $sticks.Keys) {
        $name = @{ lstick = (Get-Text 'Left'); rstick = (Get-Text 'Right') }[$key]
        $old = [pscustomobject]@{
            OffsetX  = [double](Get-ConfigValue -Table $current[$key] -Key 'OffsetX' -Default 0.0)
            OffsetY  = [double](Get-ConfigValue -Table $current[$key] -Key 'OffsetY' -Default 0.0)
            Deadzone = [double](Get-ConfigValue -Table $current[$key] -Key 'Deadzone' -Default $limit.DefaultDeadzone)
            Range    = [double](Get-ConfigValue -Table $current[$key] -Key 'Range' -Default $limit.DefaultRange)
        }
        $next = $new[$key]
        if ($null -eq $next) { $next = [pscustomobject]@{ OffsetX = 0.0; OffsetY = 0.0; Deadzone = $limit.DefaultDeadzone; Range = $limit.DefaultRange } }
        & $row $name (Get-Text 'Center') (& $centre $old) (& $centre $next)
        & $row $name 'Deadzone' (& $percent $old.Deadzone) (& $percent $next.Deadzone)
        & $row $name (Get-Text 'Range') ('{0:N2}' -f $old.Range) ('{0:N2}' -f $next.Range)
        if ($measured.ContainsKey($key)) {
            # How far the measured rest values lie from the centre Lichii used so far.
            $rest = $run.Sticks[$sticks[$key]].Rest.ToArray()
            $before = (Measure-LichiiStickRadius -Point $rest -OffsetX $old.OffsetX -OffsetY $old.OffsetY | Measure-Object -Maximum).Maximum
            & $row $name (Get-Text 'Return error') (& $percent $before) (& $percent $measured[$key].ReturnError)
        }
    }
    Write-Information -MessageData (($rows | Format-Table -AutoSize | Out-String).TrimEnd()) -InformationAction Continue

    foreach ($key in @($measured.Keys | Sort-Object)) {
        $result = $measured[$key]
        $name = @{ lstick = (Get-Text 'Left stick'); rstick = (Get-Text 'Right stick') }[$key]
        if ($result.Rating -eq 'Drift') {
            Write-Warning (Get-Text '{0}: return error {1}. Lichii''s deadzone is a circle, and this command sets no more than {2}: some resting positions lie outside, there the game keeps drifting.' $name $(& $percent $result.ReturnError) $(& $percent $limit.DeadzoneMax))
        }
        elseif ($result.Rating -eq 'Imprecise') {
            Write-Warning (Get-Text '{0}: return error {1}. The stick does not spring back precisely, small movements get lost in the deadzone of {2}.' $name $(& $percent $result.ReturnError) $(& $percent $result.Deadzone))
        }
    }

    # Only the calibration values of the stick entries change.
    $playerSetting = @{}
    foreach ($key in $sticks.Keys) {
        $playerSetting["$prefix$key"] = Merge-LichiiStickCalibration -Value $entry[$key] -Calibration $new[$key]
    }
    $configAfter = Merge-LichiiConfig -Text $config.Text -Section 'Controls' -Setting $playerSetting
    $configChanged = -not $config.Exists -or $configAfter -cne $config.Text

    $profileChanged = $false
    if ($profileFile) {
        $profileControls = Get-ConfigValue -Table (ConvertFrom-LichiiConfig -Text $profileText) -Key 'Controls'
        $profileSetting = @{}
        foreach ($key in $sticks.Keys) {
            $value = Get-LichiiSetting -Section $profileControls -Key $key -Default ''
            if ($null -ne (Get-LichiiStickCalibration -Value $value)) {
                $profileSetting[$key] = Merge-LichiiStickCalibration -Value $value -Calibration $new[$key]
            }
        }
        if ($profileSetting.Count -gt 0) {
            $profileAfter = Merge-LichiiConfig -Text $profileText -Section 'Controls' -Setting $profileSetting
            $profileChanged = $profileAfter -cne $profileText
        }
    }

    if (-not $configChanged -and -not $profileChanged) {
        Write-Information -MessageData (Get-Text 'The sticks are set that way already.') -InformationAction Continue
        return
    }

    $target = @($profileFile, $config.Path | Where-Object { $_ }) -join '; '
    $action = Get-Text 'Save the stick calibration for player 1 (with a backup)'
    if ($Reset) { $action = Get-Text 'Remove the stick calibration, Lichii''s default applies again (with a backup)' }
    if ($PSCmdlet.ShouldProcess($target, $action)) {
        $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
        $backups = @()
        if ($profileChanged) { $backups += @(Save-LichiiConfigFile -Path $profileFile -Text $profileAfter -Stamp $stamp) }
        if ($configChanged) { $backups += @(Save-LichiiConfigFile -Path $config.Path -Text $configAfter -Stamp $stamp) }
        $backups = @($backups | Where-Object { $_ })
        $message = Get-Text 'Saved: stick calibration for player 1.'
        if ($Reset) { $message = Get-Text 'Reset: Lichii''s default applies to the sticks again.' }
        if (-not $profileFile) { $message += Get-Text ' No input profile was found, only the GamePad configuration has changed.' }
        if ($backups.Count -gt 0) { $message += " Backup: $($backups -join '; ')" }
        Write-Information -MessageData $message -InformationAction Continue
    }
}
