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
            throw ('Spieler 1 nutzt für die Sticks nicht das DSU-Pad der Brücke. ' +
                'Zuerst Set-LichiiGamepadLichiiConfig und Set-LichiiGamepadInputProfile ausführen, dann erneut.')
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
            throw "Spieler 1 nutzt Pad $pad, aber udp_input_servers nennt nur $($servers.Count) DSU-Server (`"$setting`"). Set-LichiiGamepadInputProfile erneut ausführen."
        }

        $run = Measure-GamepadStick -DsuServer $servers[$serverIndex] -Slot ($pad % 4) -Rounds $Rounds
        foreach ($key in $sticks.Keys) {
            $stick = $run.Sticks[$sticks[$key]]
            $measured[$key] = ConvertTo-LichiiStickCalibration -Rest $stick.Rest.ToArray() -Press $stick.Press.ToArray()
            $new[$key] = $measured[$key]
        }
    }

    # Old and new values, each stick with Lichii's defaults for what it does not set.
    Write-Information -MessageData 'Schritt 3 von 3: Ergebnis, alte und neue Werte.' -InformationAction Continue
    $percent = { param([double]$Value) '{0:N1} %' -f ($Value * 100) }
    $centre = { param($Calibration) 'x {0:+0.0;-0.0;0.0} %, y {1:+0.0;-0.0;0.0} %' -f (-100 * $Calibration.OffsetX), (-100 * $Calibration.OffsetY) }
    $rows = foreach ($key in $sticks.Keys) {
        $name = @{ lstick = 'Links'; rstick = 'Rechts' }[$key]
        $old = [pscustomobject]@{
            OffsetX  = [double](Get-ConfigValue -Table $current[$key] -Key 'OffsetX' -Default 0.0)
            OffsetY  = [double](Get-ConfigValue -Table $current[$key] -Key 'OffsetY' -Default 0.0)
            Deadzone = [double](Get-ConfigValue -Table $current[$key] -Key 'Deadzone' -Default $limit.DefaultDeadzone)
            Range    = [double](Get-ConfigValue -Table $current[$key] -Key 'Range' -Default $limit.DefaultRange)
        }
        $next = $new[$key]
        if ($null -eq $next) { $next = [pscustomobject]@{ OffsetX = 0.0; OffsetY = 0.0; Deadzone = $limit.DefaultDeadzone; Range = $limit.DefaultRange } }
        [pscustomobject]@{ Stick = $name; Wert = 'Mitte'; Alt = & $centre $old; Neu = & $centre $next }
        [pscustomobject]@{ Stick = $name; Wert = 'Deadzone'; Alt = & $percent $old.Deadzone; Neu = & $percent $next.Deadzone }
        [pscustomobject]@{ Stick = $name; Wert = 'Bereich'; Alt = '{0:N2}' -f $old.Range; Neu = '{0:N2}' -f $next.Range }
        if ($measured.ContainsKey($key)) {
            # How far the measured rest values lie from the centre Lichii used so far.
            $rest = $run.Sticks[$sticks[$key]].Rest.ToArray()
            $before = (Measure-LichiiStickRadius -Point $rest -OffsetX $old.OffsetX -OffsetY $old.OffsetY | Measure-Object -Maximum).Maximum
            [pscustomobject]@{ Stick = $name; Wert = 'Rückstellfehler'; Alt = & $percent $before; Neu = & $percent $measured[$key].ReturnError }
        }
    }
    Write-Information -MessageData (($rows | Format-Table -AutoSize | Out-String).TrimEnd()) -InformationAction Continue

    foreach ($key in @($measured.Keys | Sort-Object)) {
        $result = $measured[$key]
        $name = @{ lstick = 'Linker Stick'; rstick = 'Rechter Stick' }[$key]
        if ($result.Rating -eq 'Drift') {
            Write-Warning ("$name`: Rückstellfehler $(& $percent $result.ReturnError). Lichiis Deadzone ist ein Kreis, und mehr als " +
                "$(& $percent $limit.DeadzoneMax) setzt dieser Befehl nicht: Manche Ruhelagen liegen außerhalb, dort bleibt im Spiel Drift.")
        }
        elseif ($result.Rating -eq 'Imprecise') {
            Write-Warning ("$name`: Rückstellfehler $(& $percent $result.ReturnError). Der Stick federt ungenau zurück, " +
                "kleine Bewegungen gehen in der Deadzone von $(& $percent $result.Deadzone) verloren.")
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
        Write-Information -MessageData 'Die Sticks sind bereits so eingestellt.' -InformationAction Continue
        return
    }

    $target = @($profileFile, $config.Path | Where-Object { $_ }) -join '; '
    $action = 'Stick-Kalibrierung für Spieler 1 speichern (mit Backup)'
    if ($Reset) { $action = 'Stick-Kalibrierung entfernen, Lichiis Standard gilt wieder (mit Backup)' }
    if ($PSCmdlet.ShouldProcess($target, $action)) {
        $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
        $backups = @()
        if ($profileChanged) { $backups += @(Save-LichiiConfigFile -Path $profileFile -Text $profileAfter -Stamp $stamp) }
        if ($configChanged) { $backups += @(Save-LichiiConfigFile -Path $config.Path -Text $configAfter -Stamp $stamp) }
        $backups = @($backups | Where-Object { $_ })
        $message = 'Gespeichert: Stick-Kalibrierung für Spieler 1.'
        if ($Reset) { $message = 'Zurückgestellt: Für die Sticks gilt wieder Lichiis Standard.' }
        if (-not $profileFile) { $message += ' Ein Eingabeprofil fand sich nicht, nur die GamePad-Konfiguration ist geändert.' }
        if ($backups.Count -gt 0) { $message += " Backup: $($backups -join '; ')" }
        Write-Information -MessageData $message -InformationAction Continue
    }
}
