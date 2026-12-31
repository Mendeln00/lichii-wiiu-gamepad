function Get-MenuStickState {
    <#
    .SYNOPSIS
        Returns the stick calibration of a game for the quick menu (Schnellmenü).
    .DESCRIPTION
        Thin wrapper. ConfigPath is the GamePad config of the game profile (Spielprofil), Centre the sticks as the window
        takes them (Get-MenuStickCentre), Calibrated whether they were ever calibrated, and Waits whether a calibration
        waits for the game to end. Throws when the game has no GamePad config or player 1 is not on the DSU pad.
    .PARAMETER GameProfilePath
        The list of game profiles.
    .PARAMETER GameProfile
        The game that runs.
    .PARAMETER PendingPath
        The file of Save-PendingStickCalibration.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][string]$GameProfilePath,
        [Parameter(Mandatory)][string]$GameProfile,
        [Parameter(Mandatory)][string]$PendingPath
    )

    $command = Get-WatcherGameCommand -GameProfilePath $GameProfilePath -GameProfile $GameProfile
    $configPath = if ($command.Arguments) { Get-EdenCliConfigPath -Arguments $command.Arguments }
    if (-not $configPath) { throw (Get-Text 'The game profile "{0}" names no GamePad configuration.' $GameProfile) }
    $current = (Get-StickCalibrationTarget -LichiiConfigPath $configPath).Current
    $waits = $false
    $pending = Read-PendingStickCalibration -Path $PendingPath
    if ($pending -and $pending.ConfigPath -eq $configPath) {
        $current = $pending.Calibration
        $waits = $true
    }
    [pscustomobject]@{
        ConfigPath = $configPath
        Centre     = @{ lstick = Get-MenuStickCentre -Calibration $current.lstick; rstick = Get-MenuStickCentre -Calibration $current.rstick }
        Calibrated = $current.lstick.Count -gt 0 -or $current.rstick.Count -gt 0
        Waits      = $waits
    }
}

function Get-MenuStickCentre {
    <#
    .SYNOPSIS
        Returns centre and deadzone of a calibrated stick as X, Y, deadzone. Pure function.
    .PARAMETER Calibration
        Hashtable or object with any of OffsetX, OffsetY and Deadzone. Lichii's defaults count for what is missing.
    #>
    [CmdletBinding()]
    [OutputType([double[]])]
    param([Parameter(Mandatory)][object]$Calibration)

    $value = @{ OffsetX = 0.0; OffsetY = 0.0; Deadzone = $script:StickCalibrationLimit.DefaultDeadzone }
    foreach ($name in @($value.Keys)) {
        if ($Calibration -is [System.Collections.IDictionary]) {
            if ($Calibration.Contains($name)) { $value[$name] = $Calibration[$name] }
        }
        elseif ($Calibration.PSObject.Properties[$name]) { $value[$name] = $Calibration.$name }
    }
    # Lichii adds the offset, so the centre lies on the other side.
    , [double[]]@((0.0 - $value.OffsetX), (0.0 - $value.OffsetY), $value.Deadzone)
}

function Step-MenuCalibration {
    <#
    .SYNOPSIS
        Advances the calibration in the quick menu (Schnellmenü) by what the sticks reported, and says what to show.
    .DESCRIPTION
        Pure function around Step-StickCalibration. Returns Run (its state), Page (Still, Press, Result or Failed), Step
        (the arrow, from 0), Steps, Share (how much of the rest is over, 0 to 1), Hint, and with Result also Calibration
        (by lstick and rstick) and Lines.
    .PARAMETER Calibration
        What this function returned before, or nothing for a new run.
    .PARAMETER Sample
        Arrays of time in milliseconds, left X and Y, right X and Y, as LichiiGamepad.GamePicker.TakeSamples returns them.
    .PARAMETER Centre
        The centres the game has used so far (Get-MenuStickState), for the lines of the result.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [AllowNull()][pscustomobject]$Calibration,
        [AllowEmptyCollection()][object[]]$Sample = @(),
        [Parameter(Mandatory)][hashtable]$Centre
    )

    $run = if ($Calibration) { $Calibration.Run } else { New-StickCalibrationState }
    $hint = if ($Calibration) { $Calibration.Hint } else { '' }
    $share = if ($Calibration) { $Calibration.Share } else { 0.0 }
    if ($Sample.Count -gt 0) {
        $run = Step-StickCalibration -State $run -Sample @($Sample | ForEach-Object {
                [pscustomobject]@{ Time = $_[0]; LX = $_[1]; LY = $_[2]; RX = $_[3]; RY = $_[4] }
            })
        $label = @{ Left = (Get-Text 'left-hand'); Right = (Get-Text 'right-hand') }
        foreach ($runEvent in $run.Events) {
            $stick = if ($runEvent.Stick) { $label[$runEvent.Stick] } else { '' }
            switch ($runEvent.Kind) {
                'StillRepeated' { $hint = Get-Text 'The {0} stick moved. Once more.' $stick }
                'WrongDirection' { $hint = Get-Text 'The {0} stick went to {1}. Once more.' $stick $script:StickDirection[$runEvent.Detected].Arrow }
                'WeakPress' { $hint = Get-Text 'The {0} stick only reached {1} %. Push it as far as it goes.' $stick ([Math]::Round($runEvent.Reach * 100)) }
                'Interrupted' { $hint = Get-Text 'The {0} stick moved too early. Let go and wait for the next arrow.' $stick }
                { $_ -in 'StillDone', 'DirectionDone' } { $hint = '' }
            }
        }
        $share = if ($run.Phase -ne 'Still') { 1.0 }
        elseif ($null -eq $run.StillStart) { 0.0 }
        else { [Math]::Min(1.0, ($Sample[-1][0] - $run.StillStart) / $script:StickRunSetting.StillMs) }
    }

    $view = [pscustomobject]@{
        Run         = $run
        Page        = switch ($run.Phase) { 'Still' { 'Still' } 'Done' { 'Result' } 'Failed' { 'Failed' } default { 'Press' } }
        Step        = $run.Step
        Steps       = $run.Rounds * 8
        Share       = $share
        Hint        = $hint
        Calibration = $null
        Lines       = @()
    }
    if ($view.Page -eq 'Result') {
        $view.Calibration = @{}
        $view.Lines = @(foreach ($key in 'lstick', 'rstick') {
                $name = @{ lstick = 'Left'; rstick = 'Right' }[$key]
                $stick = $run.Sticks[$name]
                $measured = ConvertTo-LichiiStickCalibration -Rest $stick.Rest.ToArray() -Press $stick.Press.ToArray()
                $view.Calibration[$key] = $measured
                Format-MenuStickResult -Name (Get-Text $name) -Calibration $measured -Before $Centre[$key]
            })
    }
    $view
}

function Format-MenuStickResult {
    <#
    .SYNOPSIS
        Says in one sentence what the calibration found out about a stick. Pure function.
    .PARAMETER Name
        "Left" or "Right" in the chosen language.
    .PARAMETER Calibration
        From ConvertTo-LichiiStickCalibration.
    .PARAMETER Before
        The centre the game has used so far (Get-MenuStickCentre).
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)][string]$Name,
        [Parameter(Mandatory)][pscustomobject]$Calibration,
        [Parameter(Mandatory)][double[]]$Before
    )

    if ($Calibration.Rating -eq 'Drift') { return Get-Text '{0}: does not spring back exactly, the game may still drift.' $Name }
    if ($Calibration.Rating -eq 'Imprecise') { return Get-Text '{0}: does not spring back exactly, small movements get lost.' $Name }
    $now = Get-MenuStickCentre -Calibration $Calibration
    $beside = [Math]::Round(100 * [Math]::Sqrt([Math]::Pow($now[0] - $Before[0], 2) + [Math]::Pow($now[1] - $Before[1], 2)))
    if ($beside -lt 2) { return Get-Text '{0}: rests in the center.' $Name }
    Get-Text '{0}: rested {1} % beside the center, that is balanced now.' $Name $beside
}
