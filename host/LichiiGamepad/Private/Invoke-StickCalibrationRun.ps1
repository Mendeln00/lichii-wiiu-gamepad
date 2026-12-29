function Get-StickCalibrationBlocker {
    <#
    .SYNOPSIS
        Says why the sticks cannot be calibrated from the window right now and what to do, or returns ''.
    .DESCRIPTION
        Pure function. A game at the GamePad writes the GamePad config back when it ends, and the watcher starts none
        while Lichii is open. The Toffee app holds the port of the board.
    .PARAMETER Program
        The program that keeps the watcher from starting a game: lichii.exe, eden-cli or '' (Get-WatcherBlocker).
    .PARAMETER ToffeeApp
        The Toffee app runs.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)][AllowEmptyString()][string]$Program,
        [switch]$ToffeeApp
    )

    if ($Program -eq 'eden-cli') {
        return Get-Text 'A game is still running on the GamePad. Save in the game and switch the GamePad off. After about a minute the game has ended. Then try again.'
    }
    if ($Program) { return Get-Text 'Lichii is still open on the PC. Close Lichii, then try again.' }
    if ($ToffeeApp) { return Get-Text 'The Toffee app is open and holds the port of the board. Close the app, then try again.' }
    ''
}

function Resume-Watcher {
    <#
    .SYNOPSIS
        Starts the watcher (Wächter) through its task after Stop-LichiiGamepadWatcher and returns whether it runs.
    .DESCRIPTION
        Thin wrapper. The task ignores a start while its last run is still ending (MultipleInstances IgnoreNew), and
        that run ends a moment after the watcher in it. So this asks again until the watcher runs. When it was
        interrupted while the old watcher was still ending, it waits for that one first.
    .PARAMETER TimeoutSeconds
        How long to wait for the new watcher.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([ValidateRange(1, 300)][int]$TimeoutSeconds = 20)

    $clock = [System.Diagnostics.Stopwatch]::StartNew()
    while (Test-WatcherRunning) {
        # Nobody told it to end.
        if ($clock.Elapsed.TotalSeconds -ge 10) { return $true }
        Start-Sleep -Milliseconds 200
    }
    $clock.Restart()
    $askAgain = 0
    while ($clock.Elapsed.TotalSeconds -lt $TimeoutSeconds) {
        if ($clock.Elapsed.TotalSeconds -ge $askAgain) {
            Start-WatcherTask -Confirm:$false -ErrorAction Stop
            $askAgain += 3
        }
        if (Test-WatcherRunning) { return $true }
        Start-Sleep -Milliseconds 200
    }
    $false
}

function Invoke-StickCalibrationRun {
    <#
    .SYNOPSIS
        Calibrates the sticks from the window of the setup: Set-LichiiGamepadStickCalibration with all it needs around it.
    .DESCRIPTION
        That command needs the bridge and the GamePad connected, but no game, and the watcher (Wächter) starts one as
        soon as the GamePad is on. So this ends the watcher, runs toffee-cli with the watcher's arguments, waits for
        the GamePad, calibrates, ends toffee-cli and starts the watcher again. The watcher starts again in every case,
        also after a stop or a failure.
        Checks first and changes nothing while Lichii, a game or the Toffee app runs, or without a watcher set up.
        The window shows its messages (ConvertFrom-SetupMessage): the header of step 1 here, the other steps, the
        arrows and the values as Set-LichiiGamepadStickCalibration writes them.
    .PARAMETER WatcherConfigPath
        Settings of the watcher. Defaults to "$env:LOCALAPPDATA\LichiiGamepad\watcher.json".
    .PARAMETER LichiiConfigPath
        The GamePad config. Defaults to "$env:LOCALAPPDATA\LichiiGamepad\lichii-gamepad.ini".
    .PARAMETER QtConfigPath
        Lichii's qt-config.ini. Defaults to "$env:APPDATA\lichii\config\qt-config.ini".
    .PARAMETER TimeoutSeconds
        How long to wait for the GamePad.
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium')]
    param(
        [string]$WatcherConfigPath = (Join-Path $env:LOCALAPPDATA 'LichiiGamepad\watcher.json'),
        [string]$LichiiConfigPath = (Join-Path $env:LOCALAPPDATA 'LichiiGamepad\lichii-gamepad.ini'),
        [string]$QtConfigPath = (Join-Path $env:APPDATA 'lichii\config\qt-config.ini'),
        [ValidateRange(1, 86400)][int]$TimeoutSeconds = 300
    )

    $say = { Write-Information -MessageData $args[0] -InformationAction Continue }
    if (-not $PSCmdlet.ShouldProcess((Get-Text 'Sticks of the GamePad'), (Get-Text 'Calibrate, stopping the watcher meanwhile and starting it again'))) {
        & $say (Get-Text "The calibration stops the watcher, connects the GamePad, measures the sticks and saves the values with a backup:`n  GamePad configuration: {0}`n  Input profile in: {1}`nAfter that the watcher starts again." $LichiiConfigPath $(Join-Path (Split-Path -Parent $QtConfigPath) 'input'))
        return
    }

    try { $setting = Get-WatcherSetting -Path $WatcherConfigPath }
    catch { throw (Get-Text '{0} In the window, "Repair" does that with "Register the watcher anew".' $_.Exception.Message) }
    $check = {
        $reason = Get-StickCalibrationBlocker -Program (Get-WatcherBlocker) -ToffeeApp:(@(Get-ToffeeAppProcess).Count -gt 0)
        if ($reason) { throw $reason }
    }
    & $check

    $bridge = @{ Toffee = $null }
    try {
        & $say (Get-Text "== Step 1 of 4: {0} ==`nSwitch the GamePad on if it is off. It goes on by itself in a moment, no game starts meanwhile." $(@(Get-SetupStepTitle -Calibration)[0]))
        Stop-LichiiGamepadWatcher -Confirm:$false 6>&1 | Skip-InformationRecord
        Wait-GamepadReady -Bridge $bridge -Setting $setting -TimeoutSeconds $TimeoutSeconds
        # The watcher may have started a game just before it ended.
        & $check
        Set-LichiiGamepadStickCalibration -LichiiConfigPath $LichiiConfigPath -QtConfigPath $QtConfigPath -Confirm:$false
    }
    finally {
        # Runs after a stop too. toffee-cli first: it holds the port that the watcher needs.
        if ($bridge.Toffee) { $null = Close-ToffeeCli -Toffee $bridge.Toffee }
        $failure = ''
        try { $running = Resume-Watcher }
        catch {
            $running = $false
            $failure = " $($_.Exception.Message)"
        }
        if ($running) { & $say (Get-Text 'The watcher is running again. If the GamePad is on, the game starts in a moment.') }
        else { Write-Warning (Get-Text 'The watcher could not be started again.{0} "Repair" with "Register the watcher anew" gets it running, otherwise the next logon to Windows does.' $failure) }
    }
}
